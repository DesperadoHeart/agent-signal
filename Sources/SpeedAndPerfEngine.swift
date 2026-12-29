import Foundation

enum PerformanceScoreCalculator {
  /// Computes the 7-dimension weighted geometric mean performance score (reference = 1000, uncapped).
  static func compute(
    source: AgentSource,
    responses: [NormalizedResponse],
    actions: [ToolAction],
    now: Date,
    baseline14dScore: Double? = nil
  ) -> PerfScoreResult {
    let cutoff = now.addingTimeInterval(-1800)
    let sample = responses
      .filter { $0.end >= cutoff && $0.end <= now }
      .sorted { $0.end == $1.end ? $0.key < $1.key : $0.end > $1.end }
      .prefix(20)
    let n = sample.count
    guard n >= 3 else {
      let empty = PerfComponentID.allCases.map {
        PerfComponentReading(component: $0, rawValue: nil, subScore: nil, samples: 0, absentReason: .fewSamples)
      }
      return PerfScoreResult(score: nil, sampleCount: n, components: empty, baselineDeltaPercent: nil)
    }

    let sampleArr = Array(sample)
    let spanStart = sampleArr.map { min($0.start, $0.end.addingTimeInterval(-0.5)) }.min() ?? now
    let completedActions = actions.filter { action in
      guard let res = action.resultAt else { return false }
      let dur = res.timeIntervalSince(action.callAt)
      return action.callAt >= spanStart && res <= now && dur >= 0 && dur <= 900
    }

    var intervals: [(Double, Double)] = sampleArr.map {
      (min($0.start, $0.end.addingTimeInterval(-0.5)).timeIntervalSince1970, $0.end.timeIntervalSince1970)
    }
    for act in completedActions {
      if let res = act.resultAt {
        intervals.append((act.callAt.timeIntervalSince1970, res.timeIntervalSince1970))
      }
    }
    let activeSec = unionLength(intervals)

    var readings: [PerfComponentReading] = []
    var weightedLogSum = 0.0
    var weightSum = 0.0

    func addReading(_ id: PerfComponentID, raw: Double?, ratio: Double?, samples: Int, absent: PerfAbsentReason?) {
      if let raw, let ratio, ratio.isFinite, ratio > 0 {
        let clamped: Double
        if id == .T {
          clamped = max(0.01, ratio)
        } else {
          clamped = max(0.05, min(20.0, ratio))
        }
        weightedLogSum += id.weight * log(clamped)
        weightSum += id.weight
        readings.append(PerfComponentReading(component: id, rawValue: raw, subScore: 1000.0 * clamped, samples: samples, absentReason: nil))
      } else {
        readings.append(PerfComponentReading(component: id, rawValue: nil, subScore: nil, samples: samples, absentReason: absent ?? .fewSamples))
      }
    }

    // T: Output throughput (tok/s)
    let sumOut = sampleArr.reduce(0.0) { $0 + Double($1.outputTokens) }
    let sumDur = sampleArr.reduce(0.0) { $0 + $1.durationSeconds }
    let throughput = sumDur > 0 ? sumOut / sumDur : 0
    addReading(.T, raw: throughput, ratio: throughput / 50.0, samples: n, absent: nil)

    // L: First-content latency P50 (ms)
    if !source.supportsFirstContentLatency {
      addReading(.L, raw: nil, ratio: nil, samples: 0, absent: .notRecorded)
    } else {
      let latencies = sampleArr.compactMap(\.firstContentLatencyMs).sorted()
      if latencies.count >= 3 {
        let mid = latencies.count / 2
        let p50 = latencies.count % 2 == 1 ? latencies[mid] : (latencies[mid - 1] + latencies[mid]) / 2.0
        addReading(.L, raw: p50, ratio: 5000.0 / max(p50, 250.0), samples: latencies.count, absent: nil)
      } else {
        addReading(.L, raw: nil, ratio: nil, samples: latencies.count, absent: .fewSamples)
      }
    }

    // N: Tool pace (calls per active minute)
    if completedActions.count >= 3 && activeSec > 0 {
      let pace = Double(completedActions.count) / (activeSec / 60.0)
      addReading(.N, raw: pace, ratio: pace / 3.0, samples: completedActions.count, absent: nil)
    } else {
      addReading(.N, raw: nil, ratio: nil, samples: completedActions.count, absent: .fewSamples)
    }

    // R: Reasoning throughput (tok/s)
    if !source.supportsReasoningSplit {
      addReading(.R, raw: nil, ratio: nil, samples: 0, absent: .notRecorded)
    } else {
      let reasoningResps = sampleArr.filter { min($0.reasoningTokens, $0.outputTokens) > 0 }
      if reasoningResps.count >= 3 {
        let rOut = reasoningResps.reduce(0.0) { $0 + Double(min($1.reasoningTokens, $1.outputTokens)) }
        let rDur = reasoningResps.reduce(0.0) { $0 + $1.durationSeconds }
        let rRate = rDur > 0 ? rOut / rDur : 0
        addReading(.R, raw: rRate, ratio: rRate / 20.0, samples: reasoningResps.count, absent: nil)
      } else {
        addReading(.R, raw: nil, ratio: nil, samples: reasoningResps.count, absent: .fewSamples)
      }
    }

    // H: Cache hit rate
    if source == .hermes {
      addReading(.H, raw: nil, ratio: nil, samples: 0, absent: .notRecorded)
    } else {
      let withInput = sampleArr.filter { $0.inputTokens > 0 }
      if withInput.count >= 3 {
        let sumCached = withInput.reduce(0.0) { $0 + Double($1.cachedInputTokens) }
        let sumInput = withInput.reduce(0.0) { $0 + Double($1.inputTokens) }
        let hitRate = sumInput > 0 ? sumCached / sumInput : 0
        addReading(.H, raw: hitRate, ratio: hitRate / 0.95, samples: withInput.count, absent: nil)
      } else {
        addReading(.H, raw: nil, ratio: nil, samples: withInput.count, absent: .fewSamples)
      }
    }

    // U: Tool duration geometric mean (ms)
    if completedActions.count >= 3 {
      let logSum = completedActions.reduce(0.0) { acc, act in
        let ms = max(50.0, (act.resultAt?.timeIntervalSince(act.callAt) ?? 0.05) * 1000.0)
        return acc + log(ms)
      }
      let geomMs = exp(logSum / Double(completedActions.count))
      addReading(.U, raw: geomMs, ratio: 400.0 / geomMs, samples: completedActions.count, absent: nil)
    } else {
      addReading(.U, raw: nil, ratio: nil, samples: completedActions.count, absent: .fewSamples)
    }

    // S: Tool success rate
    if completedActions.count >= 3 {
      let failed = completedActions.filter { $0.failed == true }.count
      let successRate = 1.0 - Double(failed) / Double(completedActions.count)
      addReading(.S, raw: successRate, ratio: successRate / 0.95, samples: completedActions.count, absent: nil)
    } else {
      addReading(.S, raw: nil, ratio: nil, samples: completedActions.count, absent: .fewSamples)
    }

    guard weightSum > 0 else {
      return PerfScoreResult(score: nil, sampleCount: n, components: readings, baselineDeltaPercent: nil)
    }
    let finalScore = 1000.0 * exp(weightedLogSum / weightSum)
    let delta: Double? = baseline14dScore.flatMap { base in
      base > 0 ? ((finalScore - base) / base) * 100.0 : nil
    }
    return PerfScoreResult(score: finalScore, sampleCount: n, components: readings, baselineDeltaPercent: delta)
  }

  private static func unionLength(_ intervals: [(Double, Double)]) -> Double {
    let valid = intervals.filter { $0.1 > $0.0 }.sorted { $0.0 < $1.0 }
    guard var current = valid.first else { return 0 }
    var total = 0.0
    for next in valid.dropFirst() {
      if next.0 <= current.1 {
        current.1 = max(current.1, next.1)
      } else {
        total += current.1 - current.0
        current = next
      }
    }
    total += current.1 - current.0
    return total
  }
}

struct LiveEngineTickOutput: Sendable {
  let overallOutputTPS: Double
  let overallTotalTPS: Double
  let overallCostPerSecUSD: Double
  let estimatedShare: Double
  let activeAgentCount: Int
  let agents: [AgentLiveSnapshot]
  let standbyAgents: [AgentLiveSnapshot]
  let sourceSummaries: [SourceLiveSummary]
  let overallHistory1m: [SpeedHistoryPoint]
  let overallPerfScore: PerfScoreResult?
  let dailyPeakTPS: Double
  let didBeatDailyRecord: Bool
}

final class MultiAgentSpeedEngine {
  private var historyRing: [SpeedHistoryPoint] = []
  private var sourceHistoryRings: [AgentSource: [Double]] = [:]
  private var historySeq = 0
  private var currentDayKey = ""
  private(set) var dailyPeakTPS: Double = 0
  private var recentMainAgentsToday: [String: AgentLiveSnapshot] = [:]

  func tick(
    agents: [String: ParsedAgentState],
    detectedSources: Set<AgentSource>,
    enabledSources: Set<AgentSource>,
    subscriptionExcluded: Set<AgentSource>,
    pricing: PricingCatalog,
    todayBySource: [AgentSource: DailySourceStats],
    baselineScores: [String: Double],
    initialPeakTPS: Double,
    quotas: [AgentSource: [QuotaWindowReading]],
    now: Date
  ) -> LiveEngineTickOutput {
    let dayKey = HistoryStore.dayKey(for: now)
    if dayKey != currentDayKey {
      currentDayKey = dayKey
      dailyPeakTPS = initialPeakTPS
      recentMainAgentsToday.removeAll()
    } else if initialPeakTPS > dailyPeakTPS {
      dailyPeakTPS = initialPeakTPS
    }

    let windowStart = now.addingTimeInterval(-3.0)
    func overlap(_ s: Date, _ e: Date) -> Double {
      max(0.0, min(e, now).timeIntervalSince(max(s, windowStart)))
    }

    let allRecent = agents.values.flatMap(\.responses).filter {
      let age = now.timeIntervalSince($0.end)
      return age >= 0 && age <= 1800
    }.sorted { $0.end > $1.end }

    var liveAgents: [AgentLiveSnapshot] = []
    var sourceTotals: [AgentSource: (outTPS: Double, totTPS: Double, estTPS: Double, costSec: Double, active: Int)] = [:]
    var overallOutTPS = 0.0
    var overallTotTPS = 0.0
    var overallEstTPS = 0.0
    var overallCostSec = 0.0

    for (_, st) in agents {
      guard enabledSources.contains(st.source) else { continue }
      let recentSelf = st.responses.filter {
        let age = now.timeIntervalSince($0.end)
        return age >= 0 && age <= 600
      }.sorted { $0.end > $1.end }.prefix(3)
      let sameModel = st.model.map { m in Array(allRecent.filter { $0.model == m }.prefix(10)) } ?? []
      let sameSource = Array(allRecent.filter { $0.source == st.source }.prefix(10))
      let refs = !recentSelf.isEmpty ? Array(recentSelf) : (!sameModel.isEmpty ? sameModel : sameSource)
      let refDur = refs.reduce(0.0) { $0 + $1.durationSeconds }
      let refOutRate = refDur > 0 ? Double(refs.reduce(0) { $0 + $1.outputTokens }) / refDur : nil
      let refTotRate = refDur > 0 ? Double(refs.reduce(0) { $0 + $1.totalTokens }) / refDur : nil
      let refCostRate: Double = {
        guard refDur > 0 else { return 0 }
        let c = refs.reduce(0.0) { $0 + (pricing.costUSD(for: $1) ?? 0) }
        return c / refDur
      }()

      var measuredOut = 0.0
      var measuredTot = 0.0
      var measuredCost = 0.0
      for r in st.responses {
        let ov = overlap(r.start, r.end)
        guard ov > 0 else { continue }
        let frac = ov / r.durationSeconds
        measuredOut += Double(r.outputTokens) * frac
        measuredTot += Double(r.totalTokens) * frac
        measuredCost += (pricing.costUSD(for: r) ?? 0) * frac
      }

      let isGenerating = st.phase == .generating && now.timeIntervalSince(st.lastEventAt) <= 300
      var estOut = 0.0
      var estTot = 0.0
      var estCost = 0.0
      if isGenerating, let gStart = st.generatingStartedAt, let refOutRate {
        let latestEnd = st.responses.map(\.end).max() ?? gStart
        let ov = overlap(max(gStart, latestEnd), now)
        estOut = refOutRate * ov
        estTot = (refTotRate ?? refOutRate) * ov
        estCost = refCostRate * ov
      }

      let outTPS = (measuredOut + estOut) / 3.0
      let totTPS = (measuredTot + estTot) / 3.0
      let rawCostSec = (measuredCost + estCost) / 3.0
      let costSec = subscriptionExcluded.contains(st.source) ? 0.0 : rawCostSec

      let isActive = isGenerating || outTPS > 0.05 || (st.phase == .tools && now.timeIntervalSince(st.lastEventAt) <= 120)
      let baseline = st.model.flatMap { baselineScores["\(st.source.rawValue):\($0)"] }
      let perf = PerformanceScoreCalculator.compute(
        source: st.source,
        responses: st.responses,
        actions: st.actions,
        now: now,
        baseline14dScore: baseline
      )

      let sigState: SignalState
      if isGenerating || (st.phase == .tools && now.timeIntervalSince(st.lastEventAt) <= 600) {
        sigState = .running
      } else if !st.responses.isEmpty {
        sigState = .completed
      } else {
        sigState = .unknown
      }

      let snap = AgentLiveSnapshot(
        id: st.agentID,
        source: st.source,
        title: st.title,
        project: st.project,
        model: st.model,
        phase: isActive ? (isGenerating ? .generating : st.phase) : .idle,
        lastEventAt: st.lastEventAt,
        outputTPS: (isGenerating && refOutRate == nil && measuredOut == 0) ? nil : outTPS,
        totalTPS: (isGenerating && refTotRate == nil && measuredTot == 0) ? nil : totTPS,
        estimated: estOut > 0,
        costPerSecUSD: costSec,
        todayCostUSD: st.responses.filter { HistoryStore.dayKey(for: $0.end) == dayKey }
          .reduce(0.0) { $0 + (pricing.costUSD(for: $1) ?? 0) },
        perfScore: perf.score != nil ? perf : nil,
        mode: st.mode,
        isSubAgent: st.isSubAgent,
        isStandby: false,
        signalState: sigState
      )

      if isActive {
        liveAgents.append(snap)
        overallOutTPS += outTPS
        overallTotTPS += totTPS
        overallEstTPS += estOut / 3.0
        overallCostSec += costSec
        var t = sourceTotals[st.source] ?? (0, 0, 0, 0, 0)
        t.outTPS += outTPS
        t.totTPS += totTPS
        t.estTPS += estOut / 3.0
        t.costSec += costSec
        t.active += 1
        sourceTotals[st.source] = t
      }

      if !st.isSubAgent && HistoryStore.dayKey(for: st.lastEventAt) == dayKey {
        recentMainAgentsToday[st.agentID] = AgentLiveSnapshot(
          id: snap.id, source: snap.source, title: snap.title, project: snap.project,
          model: snap.model, phase: .idle, lastEventAt: snap.lastEventAt,
          outputTPS: 0, totalTPS: 0, estimated: false, costPerSecUSD: 0,
          todayCostUSD: snap.todayCostUSD, perfScore: snap.perfScore, mode: snap.mode,
          isSubAgent: false, isStandby: true, signalState: snap.signalState
        )
      }
    }

    liveAgents.sort { ($0.outputTPS ?? -1) > ($1.outputTPS ?? -1) }
    let standby = Array(recentMainAgentsToday.values.sorted { $0.lastEventAt > $1.lastEventAt }.prefix(5))

    historySeq += 1
    historyRing.append(SpeedHistoryPoint(id: historySeq, timestamp: now, outputTPS: overallOutTPS, totalTPS: overallTotTPS, costPerSecUSD: overallCostSec))
    if historyRing.count > 120 { historyRing.removeFirst(historyRing.count - 120) }

    var beatRecord = false
    if overallOutTPS > dailyPeakTPS && overallOutTPS >= 10 {
      beatRecord = dailyPeakTPS > 0
      dailyPeakTPS = overallOutTPS
    }

    var summaries: [SourceLiveSummary] = []
    for src in AgentSource.allCases {
      let t = sourceTotals[src] ?? (0, 0, 0, 0, 0)
      var ring = sourceHistoryRings[src] ?? []
      ring.append(t.outTPS)
      if ring.count > 120 { ring.removeFirst(ring.count - 120) }
      sourceHistoryRings[src] = ring

      let td = todayBySource[src]
      let todayCost = subscriptionExcluded.contains(src) ? 0.0 : (td?.costUSD ?? 0.0)
      summaries.append(SourceLiveSummary(
        source: src,
        detected: detectedSources.contains(src) || (td?.requests ?? 0) > 0,
        enabled: enabledSources.contains(src),
        activeAgentCount: t.active,
        outputTPS: t.outTPS,
        totalTPS: t.totTPS,
        estimatedShare: t.outTPS > 0 ? min(1, t.estTPS / t.outTPS) : 0,
        costPerSecUSD: t.costSec,
        todayCostUSD: todayCost,
        todayOutputTokens: td?.outputTokens ?? 0,
        todayTotalTokens: (td?.inputTokens ?? 0) + (td?.outputTokens ?? 0),
        todayRequests: td?.requests ?? 0,
        history1m: ring,
        quotas: quotas[src] ?? []
      ))
    }

    let scorePool = !liveAgents.isEmpty ? liveAgents : standby
    let scoredValues = scorePool.compactMap { $0.perfScore }
    let overallPerf: PerfScoreResult? = scoredValues.max { ($0.score ?? 0) < ($1.score ?? 0) }

    return LiveEngineTickOutput(
      overallOutputTPS: overallOutTPS,
      overallTotalTPS: overallTotTPS,
      overallCostPerSecUSD: overallCostSec,
      estimatedShare: overallOutTPS > 0 ? min(1, overallEstTPS / overallOutTPS) : 0,
      activeAgentCount: liveAgents.count,
      agents: liveAgents,
      standbyAgents: standby,
      sourceSummaries: summaries,
      overallHistory1m: historyRing,
      overallPerfScore: overallPerf,
      dailyPeakTPS: dailyPeakTPS,
      didBeatDailyRecord: beatRecord
    )
  }
}

/// Pure, stateful multi-agent Traffic Light tracker bridged directly from Dashboard's MultiAgentSpeedEngine.
/// Keeps running agents lit yellow with live Dashboard tok/s, retains finished agents green until stale,
/// and falls back to recent standby sessions on launch.
struct HubTrafficLightTracker {
  private var retained: [String: SignalSnapshot] = [:]
  private var seenActiveIDs: Set<String> = []

  mutating func update(
    activeAgents: [AgentLiveSnapshot],
    standbyAgents: [AgentLiveSnapshot],
    now: Date = Date()
  ) -> [SignalSnapshot] {
    var currentActiveIDs = Set<String>()
    for a in activeAgents {
      let isRunning = a.phase == .generating || a.phase == .tools || (a.outputTPS ?? 0) > 0
      guard isRunning else { continue }
      currentActiveIDs.insert(a.id)
      seenActiveIDs.insert(a.id)

      let existing = retained[a.id]
      let changedAt = (existing?.state == .running ? existing?.changedAt : nil) ?? now
      let title = formattedTitle(for: a)
      let thread = ThreadRecord(id: a.id, title: title, path: a.id, project: a.project)
      retained[a.id] = SignalSnapshot(
        thread: thread,
        state: .running,
        changedAt: changedAt,
        lastEventAt: a.lastEventAt,
        note: a.model,
        outputTokensPerSecond: a.outputTPS,
        speedNote: a.estimated ? "面板估算" : "面板实测",
        speedEstimated: a.estimated
      )
    }

    let standbyByID = Dictionary(uniqueKeysWithValues: standbyAgents.map { ($0.id, $0) })

    // Transition previously active agents that finished into retained green (.completed) state
    for id in seenActiveIDs where !currentActiveIDs.contains(id) {
      guard var snap = retained[id] else { continue }
      if snap.state == .running {
        snap.state = .completed
        snap.changedAt = now
        snap.outputTokensPerSecond = nil
        snap.speedNote = "已完成"
        snap.speedEstimated = false
        if let sb = standbyByID[id] {
          snap.lastEventAt = max(snap.lastEventAt ?? sb.lastEventAt, sb.lastEventAt)
        }
        retained[id] = snap
      }
    }

    // Prune stale completed entries so Traffic Light stays clean
    let hasActiveNow = !currentActiveIDs.isEmpty
    retained = retained.filter { _, snap in
      guard snap.state == .completed else { return true }
      let age = now.timeIntervalSince(snap.changedAt ?? snap.lastEventAt ?? now)
      if hasActiveNow && age > 900 { return false }
      if age > 1800 { return false }
      return true
    }

    var merged: [String: SignalSnapshot] = retained

    // Fallback on fresh launch: show up to 3 recently active standby sessions (within 30 min) as green
    if merged.isEmpty {
      let recentStandby = standbyAgents
        .filter { now.timeIntervalSince($0.lastEventAt) <= 1800 }
        .sorted { $0.lastEventAt > $1.lastEventAt }
        .prefix(3)
      for a in recentStandby {
        let thread = ThreadRecord(id: a.id, title: formattedTitle(for: a), path: a.id, project: a.project)
        merged[a.id] = SignalSnapshot(
          thread: thread,
          state: .completed,
          changedAt: a.lastEventAt,
          lastEventAt: a.lastEventAt,
          note: a.model,
          outputTokensPerSecond: nil,
          speedNote: "近期会话",
          speedEstimated: false
        )
      }
    }

    let sorted = merged.values.sorted { lhs, rhs in
      let lp = Self.sortOrder(for: lhs.state)
      let rp = Self.sortOrder(for: rhs.state)
      if lp != rp { return lp < rp }
      if lhs.state == .running {
        let ls = lhs.outputTokensPerSecond ?? -1
        let rs = rhs.outputTokensPerSecond ?? -1
        if abs(ls - rs) > 0.01 { return ls > rs }
      }
      let ld = lhs.lastEventAt ?? lhs.changedAt ?? .distantPast
      let rd = rhs.lastEventAt ?? rhs.changedAt ?? .distantPast
      if ld != rd { return ld > rd }
      return lhs.id < rhs.id
    }

    return Array(sorted.prefix(9))
  }

  private func formattedTitle(for agent: AgentLiveSnapshot) -> String {
    let badge = "[\(agent.source.shortBadge)]"
    let base = agent.title.trimmingCharacters(in: .whitespacesAndNewlines)
    if base.isEmpty { return "\(badge) \(agent.source.displayName)" }
    if base.hasPrefix(badge) { return base }
    return "\(badge) \(base)"
  }

  static func sortOrder(for state: SignalState) -> Int {
    switch state {
    case .attention: return 0
    case .interrupted: return 1
    case .running: return 2
    case .completed: return 3
    case .unknown: return 4
    case .offline: return 5
    }
  }
}
