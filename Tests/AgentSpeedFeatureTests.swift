import AppKit
import Foundation
import SQLite3

@main struct AgentSpeedFeatureTests {
  static var checks = 0
  static func expect(_ condition: @autoclosure () -> Bool, _ label: String) {
    checks += 1
    if !condition() { fputs("FAIL: \(label)\n", stderr); exit(1) }
  }

  static func main() throws {
    // 1. Sources & pricing catalog (table v20 incl. Claude 5.6, Gemini 4, MiniMax M4)
    expect(AgentSource.allCases.count == 25, "Covers all 25 Agent sources")
    let pricing = PricingCatalog.shared
    expect(pricing.resolve(model: "anthropic/claude-opus-5.6[1m]")?.id == "claude-opus-5.6", "Resolves Opus 5.6 with prefix & modifier")
    expect(pricing.resolve(model: "claude-sonnet-5-6@default")?.id == "claude-sonnet-5.6", "Resolves Sonnet 5.6 with alias & @default")
    expect(pricing.resolve(model: "MiniMax-M4-Highspeed")?.vendor == "minimax", "Resolves MiniMax-M4-Highspeed")
    expect(pricing.resolve(model: "gemini-4-neon")?.vendor == "google", "Resolves Gemini 4 Neon")
    let fastResp = NormalizedResponse(
      key: "t1", source: .claudeCode, agentID: "a1", sessionTitle: "s", project: "p",
      model: "claude-opus-5.6", provider: "anthropic",
      start: Date(timeIntervalSince1970: 100), firstContentAt: Date(timeIntervalSince1970: 101), end: Date(timeIntervalSince1970: 110),
      inputTokens: 1_000_000, cachedInputTokens: 0, cacheWriteTokens: 0, outputTokens: 1_000_000, reasoningTokens: 0,
      executionTier: .fast, reasoningEffort: .high, isAdvisor: false
    )
    expect(abs((pricing.costUSD(for: fastResp) ?? 0) - 48.0) < 0.001, "Opus 5.6 fast pricing ($8 + $40)")

    // 2. 38 currencies
    expect(CurrencyCatalog.supported.count == 38, "Supports exactly 38 currencies")
    let cny = CurrencyCatalog.shared.format(usd: 10, code: "CNY")
    expect(cny.hasPrefix("¥"), "Formats CNY currency symbol")

    // 3. Performance score 7-dim geometric mean (ref = 1000)
    let now = Date(timeIntervalSince1970: 10_000)
    let refResps: [NormalizedResponse] = (0..<3).map { i in
      let start = now.addingTimeInterval(Double(-30 + i * 10))
      return NormalizedResponse(
        key: "r\(i)", source: .codex, agentID: "ag", sessionTitle: "t", project: "p",
        model: "gpt-5.4", provider: "openai",
        start: start, firstContentAt: start.addingTimeInterval(5.0), end: start.addingTimeInterval(10.0),
        inputTokens: 1000, cachedInputTokens: 950, cacheWriteTokens: 0, outputTokens: 500, reasoningTokens: 200,
        executionTier: .standard, reasoningEffort: .medium, isAdvisor: false
      )
    }
    let actions: [ToolAction] = (0..<3).map { i in
      let t0 = now.addingTimeInterval(Double(-28 + i * 10))
      return ToolAction(callID: "c\(i)", name: "bash", callAt: t0, resultAt: t0.addingTimeInterval(0.4), failed: false)
    }
    let perf = PerformanceScoreCalculator.compute(source: .codex, responses: refResps, actions: actions, now: now)
    expect(perf.score != nil && abs((perf.score ?? 0) - 1000) < 120, "Reference-level responses score near 1000")

    // MiniMax Code does not record reasoning split
    let mmPerf = PerformanceScoreCalculator.compute(source: .minimaxCode, responses: refResps, actions: actions, now: now)
    let rComp = mmPerf.components.first { $0.component == .R }
    expect(rComp?.absentReason == .notRecorded, "MiniMax marks reasoning split as notRecorded")

    // 4. MiniMax Code SQLite parser incl. v1.13.2 advisor calls
    let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("cs-mm-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }
    let dbPath = tmpDir.appendingPathComponent("runtime-state.sqlite").path
    var db: OpaquePointer?
    expect(sqlite3_open(dbPath, &db) == SQLITE_OK, "Create temp MiniMax SQLite fixture")
    let ddl = """
    CREATE TABLE local_runtime_sessions(session_id TEXT, parent_session_id TEXT, workspace_dir TEXT, extra_data_json TEXT, updated_at_ms INTEGER);
    CREATE TABLE local_runtime_message_rows(id INTEGER, session_id TEXT, msg_id TEXT, role TEXT, turn_id TEXT, created_at_ms INTEGER, data_json TEXT);
    INSERT INTO local_runtime_sessions VALUES ('s1', NULL, '/tmp/demo', '{}', \(Int64(now.timeIntervalSince1970 * 1000)));
    """
    sqlite3_exec(db, ddl, nil, nil, nil)
    let dataJSON = """
    {"usage":{"input_tokens":500,"cache_read":100,"cache_write":0,"output_tokens":200,"request_duration_ms":2000,"decode_duration_ms":1500},"tool_calls":[{"tool_call_id":"tc1","tool_name":"advisor","tool_call_status":"ok","tool_call_result_data":"{\\"details\\":{\\"providerId\\":\\"minimax\\",\\"modelId\\":\\"MiniMax-M4\\",\\"durationMs\\":1000,\\"inputTokens\\":400,\\"cacheReadTokens\\":100,\\"cacheWriteTokens\\":0,\\"outputTokens\\":120}}"}]}
    """
    var stmt: OpaquePointer?
    sqlite3_prepare_v2(db, "INSERT INTO local_runtime_message_rows VALUES (1, 's1', 'm1', 'assistant', 't1', ?, ?)", -1, &stmt, nil)
    sqlite3_bind_int64(stmt, 1, Int64(now.timeIntervalSince1970 * 1000))
    sqlite3_bind_text(stmt, 2, (dataJSON as NSString).utf8String, -1, nil)
    sqlite3_step(stmt)
    sqlite3_finalize(stmt)
    sqlite3_close(db)

    var seen = Set<String>()
    let (_, mmResps) = MinimaxCodeParser.parseDatabase(path: dbPath, seenKeys: &seen, now: now)
    expect(mmResps.count == 2, "MiniMax parser emits step row + advisor call")
    let advisor = mmResps.first { $0.isAdvisor }
    expect(advisor?.key == "minimaxCode:m1#tc1" && advisor?.outputTokens == 120 && advisor?.model == "MiniMax-M4", "Advisor key, tokens, and model parsed accurately")
    expect(advisor?.firstContentAt == nil, "Advisor call has no firstContentAt (avg speed only)")

    // 5. HistoryStore SQLite persistence + dedup + CSV export
    let histPath = tmpDir.appendingPathComponent("history.sqlite").path
    let store = HistoryStore(path: histPath)
    store.ingest(responses: mmResps, pricing: pricing)
    store.ingest(responses: mmResps, pricing: pricing) // duplicate must be ignored
    let today = HistoryStore.dayKey(for: now)
    let report = store.queryPeriod(startDay: today, endDay: today)
    expect(report.totalRequests == 2 && report.totalOutputTokens == 320, "HistoryStore deduplicates responses")
    let csv = store.exportCSV(report: report)
    expect(csv.contains("day,input_tokens,output_tokens") && csv.contains(today), "HistoryStore exports CSV")

    // 6. Antigravity quota model-group separation (v1.13.2 #125)
    let quota = QuotaMonitor()
    let gemResp = NormalizedResponse(
      key: "ag1", source: .antigravity, agentID: "a", sessionTitle: "t", project: "p",
      model: "gemini-4-neon", provider: "google",
      start: now.addingTimeInterval(-5), firstContentAt: nil, end: now,
      inputTokens: 1_000_000, cachedInputTokens: 0, cacheWriteTokens: 0, outputTokens: 0, reasoningTokens: 0,
      executionTier: .standard, reasoningEffort: .unknown, isAdvisor: false
    )
    let claResp = NormalizedResponse(
      key: "ag2", source: .antigravity, agentID: "a", sessionTitle: "t", project: "p",
      model: "claude-opus-5.6", provider: "anthropic",
      start: now.addingTimeInterval(-5), firstContentAt: nil, end: now,
      inputTokens: 1_000_000, cachedInputTokens: 0, cacheWriteTokens: 0, outputTokens: 0, reasoningTokens: 0,
      executionTier: .standard, reasoningEffort: .unknown, isAdvisor: false
    )
    quota.record(responses: [gemResp, claResp], pricing: pricing, now: now)
    let gemSpend = quota.spend(source: .antigravity, filter: .antigravityGemini, windowSeconds: 3600, now: now)
    let claSpend = quota.spend(source: .antigravity, filter: .antigravityClaudeGPT, windowSeconds: 3600, now: now)
    expect(abs(gemSpend - 2.0) < 0.001 && abs(claSpend - 4.0) < 0.001, "Antigravity Gemini and Claude/GPT quota spend isolated")

    // 7. Heat physics, hysteresis, and 9 built-in Chinese title themes
    expect(SpeedTitleTheme.builtInThemes.count == 9, "9 built-in title themes")
    expect(abs(SpeedHeatSpring.rawHeat(value: 2000, redline: 2000) - 1.0) < 0.001, "Heat reaches 1.0 at redline")
    var ladder = TitleLadderTracker()
    expect(ladder.update(value: 100, redline: 2000, now: now) == 0, "Title requires 0.8s hold before jumping")
    expect(ladder.update(value: 100, redline: 2000, now: now.addingTimeInterval(0.9)) > 0, "Title advances after hold")

    // 8. LAN private IP guard
    expect(LanFeedServer.isLocalIPv4("127.0.0.1"), "Allows loopback IPv4")
    expect(LanFeedServer.isLocalIPv4("192.168.1.42"), "Allows RFC1918 192.168/16")
    expect(LanFeedServer.isLocalIPv4("10.0.0.5"), "Allows RFC1918 10/8")
    expect(LanFeedServer.isLocalIPv4("172.16.5.1"), "Allows RFC1918 172.16/12")
    expect(!LanFeedServer.isLocalIPv4("8.8.8.8"), "Blocks public IPv4")
    expect(LanFeedServer.isLocalIPv6("::1"), "Allows loopback IPv6")
    expect(LanFeedServer.isLocalIPv6("fe80::1%en0"), "Allows link-local IPv6")
    expect(!LanFeedServer.isLocalIPv6("2001:4860:4860::8888"), "Blocks public IPv6")

    // 9. Antigravity SQLite + protobuf parser (METRICS 4.8)
    func encodeVarint(_ val: UInt64) -> [UInt8] {
      var v = val; var out: [UInt8] = []
      while v >= 0x80 { out.append(UInt8((v & 0x7F) | 0x80)); v >>= 7 }
      out.append(UInt8(v))
      return out
    }
    func pbVarint(_ field: UInt64, _ val: UInt64) -> [UInt8] {
      encodeVarint((field << 3) | 0) + encodeVarint(val)
    }
    func pbBytes(_ field: UInt64, _ bytes: [UInt8]) -> [UInt8] {
      encodeVarint((field << 3) | 2) + encodeVarint(UInt64(bytes.count)) + bytes
    }
    func pbString(_ field: UInt64, _ str: String) -> [UInt8] {
      pbBytes(field, Array(str.utf8))
    }
    func pbTimestamp(_ field: UInt64, seconds: Int64, nanos: Int64 = 0) -> [UInt8] {
      pbBytes(field, pbVarint(1, UInt64(bitPattern: seconds)) + pbVarint(2, UInt64(bitPattern: nanos)))
    }
    func insertBlob(_ db: OpaquePointer?, _ sql: String, _ bytes: [UInt8]) {
      var st: OpaquePointer?
      sqlite3_prepare_v2(db, sql, -1, &st, nil)
      let data = Data(bytes)
      _ = data.withUnsafeBytes { raw in
        sqlite3_bind_blob(st, 1, raw.baseAddress, Int32(bytes.count), unsafeBitCast(-1, to: sqlite3_destructor_type.self))
      }
      sqlite3_step(st)
      sqlite3_finalize(st)
    }

    expect(pricing.resolve(model: "Gemini Neon (High)")?.id == "gemini-4-neon", "Resolves Gemini display name with (High)")
    let agDBPath = tmpDir.appendingPathComponent("12345678-1234-1234-1234-1234567890ab.db").path
    var agDB: OpaquePointer?
    expect(sqlite3_open(agDBPath, &agDB) == SQLITE_OK, "Create synthetic Antigravity SQLite fixture")
    sqlite3_exec(agDB, """
    CREATE TABLE steps(idx INTEGER, step_type INTEGER, status INTEGER, metadata BLOB);
    CREATE TABLE gen_metadata(idx INTEGER, data BLOB, size INTEGER);
    CREATE TABLE executor_metadata(idx INTEGER, data BLOB);
    CREATE TABLE trajectory_metadata_blob(id INTEGER, data BLOB);
    """, nil, nil, nil)
    let baseSec = Int64(now.timeIntervalSince1970)
    let trajBlob = pbString(7, "file:///Users/dev/codex-signal") + pbTimestamp(2, seconds: baseSec - 60)
    insertBlob(agDB, "INSERT INTO trajectory_metadata_blob VALUES (1, ?)", trajBlob)
    let chatModel = pbString(19, "gemini-4-neon") + pbString(21, "Gemini Neon (High)")
    let genBlob = pbBytes(1, chatModel) + pbVarint(2, 2)
    insertBlob(agDB, "INSERT INTO gen_metadata VALUES (0, ?, 0)", genBlob)
    let usageBlob = pbVarint(2, 3000) + pbVarint(3, 1200) + pbVarint(5, 250000) + pbVarint(9, 200) + pbVarint(10, 1000) + pbString(11, "resp-ag-1")
    let step2Meta = pbTimestamp(1, seconds: baseSec - 10) + pbTimestamp(7, seconds: baseSec) + pbBytes(9, usageBlob)
    insertBlob(agDB, "INSERT INTO steps VALUES (2, 15, 3, ?)", step2Meta)
    let userMeta = pbTimestamp(1, seconds: baseSec + 1)
    insertBlob(agDB, "INSERT INTO steps VALUES (3, 14, 3, ?)", userMeta)
    sqlite3_close(agDB)

    let agCursor = AntigravityConversationCursor(dbPath: agDBPath)
    var agSeen = Set<String>()
    let (agState, agNew) = agCursor.scan(seenKeys: &agSeen, configMode: ExecutionModeInfo(), now: now.addingTimeInterval(2))
    expect(agNew.count == 1, "Antigravity parser emits 1 PLANNER_RESPONSE")
    if let r = agNew.first {
      expect(r.model == "gemini-4-neon", "Antigravity resolves response_model from gen_metadata")
      expect(r.inputTokens == 253_000 && r.cachedInputTokens == 250_000, "Antigravity sums input + cache_read")
      expect(r.outputTokens == 1200 && r.reasoningTokens == 200, "Antigravity reads output and thinking tokens")
      expect(abs(r.durationSeconds - 10.0) < 0.01, "Antigravity computes duration from created_at to finished_generating_at")
    }
    expect(agState?.project == "codex-signal", "Antigravity decodes project basename from workspace_uris")
    expect(agState?.phase == .generating, "Antigravity transitions to generating after USER_INPUT step")

    // Re-scan unchanged DB emits no duplicates
    let (_, agNewAgain) = agCursor.scan(seenKeys: &agSeen, configMode: ExecutionModeInfo(), now: now.addingTimeInterval(3))
    expect(agNewAgain.isEmpty, "Antigravity incremental re-scan skips duplicates")

    // 10. SpeedHeatSpring closed-form stability regression (no idle red/cyan flickering at dt=0.5s)
    var spring = SpeedHeatSpring()
    for _ in 0..<20 { spring.step(targetValue: 2000, redline: 2000, dt: 0.5) }
    expect(abs(spring.heat - 1.0) < 0.001, "Spring settles cleanly at redline heat=1.0")
    var prev = spring.heat
    var monotonic = true
    for _ in 0..<20 {
      spring.step(targetValue: 0, redline: 2000, dt: 0.5)
      if spring.heat > prev + 1e-9 { monotonic = false }
      prev = spring.heat
    }
    expect(monotonic && spring.heat == 0.0, "Spring decays monotonically to 0 without oscillation at dt=0.5s")

    // 11. HubTrafficLightTracker all-agent pipeline (zero Codex folder dependency)
    var tl = HubTrafficLightTracker()
    let agSnap = AgentLiveSnapshot(
      id: "ag-conv-1", source: .antigravity, title: "Refactor UI", project: "/Users/dev/codex-signal",
      model: "gemini-4-neon", phase: .generating, lastEventAt: now,
      outputTPS: 142.5, totalTPS: 2200, estimated: false,
      costPerSecUSD: 0.01, todayCostUSD: 1.2, perfScore: nil,
      mode: ExecutionModeInfo(), isSubAgent: false, isStandby: false, signalState: .running
    )
    let claudeSnap = AgentLiveSnapshot(
      id: "claude-1", source: .claudeCode, title: "Fix bug", project: "/Users/dev/app",
      model: "claude-sonnet-4-6", phase: .generating, lastEventAt: now,
      outputTPS: 210.0, totalTPS: 3000, estimated: true,
      costPerSecUSD: 0.02, todayCostUSD: 0.8, perfScore: nil,
      mode: ExecutionModeInfo(), isSubAgent: false, isStandby: false, signalState: .running
    )
    let codexSnap = AgentLiveSnapshot(
      id: "codex-1", source: .codex, title: "Write tests", project: "/Users/dev/codex-signal",
      model: "gpt-5.4", phase: .tools, lastEventAt: now,
      outputTPS: 95.0, totalTPS: 1500, estimated: false,
      costPerSecUSD: 0.01, todayCostUSD: 0.4, perfScore: nil,
      mode: ExecutionModeInfo(), isSubAgent: false, isStandby: false, signalState: .running
    )
    let runningCards = tl.update(activeAgents: [agSnap, claudeSnap, codexSnap], standbyAgents: [], now: now)
    expect(runningCards.count == 3, "All 3 active multi-source agents appear in Traffic Light")
    expect(runningCards[0].id == "claude-1" && runningCards[1].id == "ag-conv-1" && runningCards[2].id == "codex-1",
      "Running cards sort by outputTPS descending")
    expect(runningCards[1].thread.title == "[AGY] Refactor UI" && runningCards[1].state == .running && runningCards[1].outputTokensPerSecond == 142.5,
      "Antigravity agent shows [AGY] badge, running lamp, and exact Dashboard speed")

    // When Antigravity finishes, it transitions to retained green (.completed)
    let afterFinish = tl.update(activeAgents: [claudeSnap, codexSnap], standbyAgents: [agSnap], now: now.addingTimeInterval(5))
    expect(afterFinish.count == 3, "Finished Antigravity card is retained")
    let agFinished = afterFinish.first { $0.id == "ag-conv-1" }
    expect(agFinished?.state == .completed && agFinished?.outputTokensPerSecond == nil,
      "Finished Antigravity card turns green with nil live speed")
    expect(totalOutputSpeedText(afterFinish) == "Total 305 tok/s", "totalOutputSpeedText sums running multi-agent speeds")

    // Token speed decimal formatting: < 10 shows 1 decimal, >= 10 shows integer (no decimals)
    expect(SpeedNumberFormatter.formatTPS(0) == "0", "formatTPS(0) == 0")
    expect(SpeedNumberFormatter.formatTPS(4.7) == "4.7", "formatTPS(4.7) shows 1 decimal")
    expect(SpeedNumberFormatter.formatTPS(9.9) == "9.9", "formatTPS(9.9) shows 1 decimal")
    expect(SpeedNumberFormatter.formatTPS(9.96) == "10", "formatTPS(9.96) rounds to 10 without decimal")
    expect(SpeedNumberFormatter.formatTPS(10.0) == "10", "formatTPS(10.0) shows no decimal")
    expect(SpeedNumberFormatter.formatTPS(42.7) == "43", "formatTPS(42.7) rounds to integer")
    expect(SpeedNumberFormatter.formatTPS(245.5) == "246", "formatTPS(245.5) rounds to integer")
    expect(SpeedNumberFormatter.formatTPS(25300) == "25k", "formatTPS(25300) formats as 25k without decimal")
    expect(SpeedNumberFormatter.formatTPS(2_400_000) == "2M", "formatTPS(2_400_000) formats as 2M without decimal")
    let lowSpeedSnap = SignalSnapshot(
      thread: ThreadRecord(id: "low-1", title: "Low speed", path: "", project: "/tmp"),
      state: .running, note: nil, outputTokensPerSecond: 4.7, speedNote: nil
    )
    let highSpeedSnap = SignalSnapshot(
      thread: ThreadRecord(id: "high-1", title: "High speed", path: "", project: "/tmp"),
      state: .running, note: nil, outputTokensPerSecond: 12.6, speedNote: nil
    )
    expect(totalOutputSpeedText([lowSpeedSnap]) == "Total 4.7 tok/s", "totalOutputSpeedText shows 1 decimal under 10")
    expect(totalOutputSpeedText([highSpeedSnap]) == "Total 13 tok/s", "totalOutputSpeedText hides decimal at/above 10")
    expect(SpeedNumberFormatter.formatTPS(0.02) == "0", "formatTPS(0.02) avoids displaying 0.0")
    expect(SpeedNumberFormatter.formatTPS(0.05) == "0.1", "formatTPS(0.05) rounds up to 0.1")
    let tinySnap = SignalSnapshot(
      thread: ThreadRecord(id: "tiny-1", title: "Tiny speed", path: "", project: "/tmp"),
      state: .running, note: nil, outputTokensPerSecond: 0.02, speedNote: nil
    )
    let kSnap = SignalSnapshot(
      thread: ThreadRecord(id: "k-1", title: "High k speed", path: "", project: "/tmp"),
      state: .running, note: nil, outputTokensPerSecond: 25300, speedNote: nil
    )
    let mSnap = SignalSnapshot(
      thread: ThreadRecord(id: "m-1", title: "High M speed", path: "", project: "/tmp"),
      state: .running, note: nil, outputTokensPerSecond: 2_400_000, speedNote: nil
    )
    expect(totalOutputSpeedText([tinySnap]) == "Total 0 tok/s", "totalOutputSpeedText avoids 0.0")
    expect(totalOutputSpeedText([kSnap]) == "Total 25k tok/s", "totalOutputSpeedText formats >=10k as k")
    expect(totalOutputSpeedText([mSnap]) == "Total 2M tok/s", "totalOutputSpeedText formats >=1M as M")
    let nilSpeedSnap = SignalSnapshot(
      thread: ThreadRecord(id: "nil-1", title: "Nil speed", path: "", project: "/tmp"),
      state: .running, note: nil, outputTokensPerSecond: nil, speedNote: nil
    )
    expect(totalOutputSpeedText([nilSpeedSnap]) == "Total 0 tok/s", "totalOutputSpeedText uses 0 instead of -- when speed is nil")
    expect(totalOutputSpeedText([nilSpeedSnap], includeLabel: false) == "0 tok/s", "menu bar fallback uses 0 tok/s instead of --")

    // SessionSoundGate: silent on first observation, alerts on transition
    var soundGate = SessionSoundGate()
    expect(!soundGate.shouldPlay(runningCards, connected: true, preview: false), "SoundGate silent on initial load")
    expect(soundGate.shouldPlay(afterFinish, connected: true, preview: false), "SoundGate plays when agent transitions to completed")
    expect(!soundGate.shouldPlay(afterFinish, connected: true, preview: false), "SoundGate silent when state unchanged")
    expect(!soundGate.shouldPlay(afterFinish, connected: true, preview: true), "SoundGate silent in preview mode")

    // ISO8601DateParser handles fractional and standard ISO timestamps
    expect(ISO8601DateParser.parse("2026-12-29T01:02:03.456Z") != nil, "ISO8601DateParser parses fractional timestamps")
    expect(ISO8601DateParser.parse("2026-12-29T01:02:03Z") != nil, "ISO8601DateParser parses standard timestamps")
    expect(ISO8601DateParser.parse(nil) == nil, "ISO8601DateParser handles nil")

    // Standby fallback on fresh launch
    var freshTL = HubTrafficLightTracker()
    let recentStandby = AgentLiveSnapshot(
      id: "ag-recent", source: .antigravity, title: "Recent chat", project: "/Users/dev/repo",
      model: "gemini-4-carbon", phase: .idle, lastEventAt: now.addingTimeInterval(-120),
      outputTPS: 0, totalTPS: 0, estimated: false,
      costPerSecUSD: 0, todayCostUSD: 0.5, perfScore: nil,
      mode: ExecutionModeInfo(), isSubAgent: false, isStandby: true, signalState: .completed
    )
    let fallbackCards = freshTL.update(activeAgents: [], standbyAgents: [recentStandby], now: now)
    expect(fallbackCards.count == 1 && fallbackCards[0].state == .completed && fallbackCards[0].speedNote == "近期会话",
      "Fresh launch falls back to recent standby agent as green card")

    // 12. ThemeAnimationEngine covers all 9 built-in themes x 14 levels (0...13) + custom fallback
    var distinctKinds = Set<ThemeAnimationKind>()
    for theme in SpeedTitleTheme.builtInThemes {
      let kind = ThemeAnimationKind.from(themeID: theme.id)
      expect(kind != .custom, "Built-in theme \(theme.id) maps to a dedicated animation kind")
      distinctKinds.insert(kind)
      var prevCadence = 0.0
      for lv in 0...13 {
        let sp = ThemeAnimationSpec.spec(themeID: theme.id, level: lv)
        expect(!sp.styleName.isEmpty, "Theme \(theme.id) Lv.\(lv) has non-empty styleName")
        expect(sp.cadenceHz > prevCadence, "Theme \(theme.id) Lv.\(lv) cadence increases with speed")
        expect(sp.particleCount > 0, "Theme \(theme.id) Lv.\(lv) has positive particleCount")
        prevCadence = sp.cadenceHz
      }
    }
    expect(distinctKinds.count == 9, "All 9 built-in themes have 9 distinct animation kinds")
    for lv in 0...13 {
      let csp = ThemeAnimationSpec.spec(themeID: "my-custom-theme", level: lv)
      expect(csp.kind == .custom && !csp.styleName.isEmpty && csp.particleCount > 0,
        "Custom theme Lv.\(lv) falls back cleanly to .custom animation")
    }

    // 13. MenuBarSpeedGauge bottom-open circular speed progress ring
    expect(MenuBarSpeedGauge.progress(forTPS: 0, redline: 120, isRunning: false) == 0,
      "MenuBarSpeedGauge idle progress is 0")
    expect(MenuBarSpeedGauge.progress(forTPS: 0, redline: 120, isRunning: true) == 0.04,
      "MenuBarSpeedGauge running without sample shows subtle start tick")
    let p1 = MenuBarSpeedGauge.progress(forTPS: 1, redline: 120)
    let p25 = MenuBarSpeedGauge.progress(forTPS: 25, redline: 120)
    let p80 = MenuBarSpeedGauge.progress(forTPS: 80, redline: 120)
    let p120 = MenuBarSpeedGauge.progress(forTPS: 120, redline: 120)
    let p500 = MenuBarSpeedGauge.progress(forTPS: 500, redline: 120)
    expect(0 < p1 && p1 < p25 && p25 < p80 && p80 < p120 && p120 == 1.0 && p500 == 1.0,
      "MenuBarSpeedGauge progress increases monotonically and clamps at 1.0")
    expect(MenuBarSpeedGauge.endAngle(forProgress: 0) == 225,
      "MenuBarSpeedGauge starts at 7:30 (225 deg)")
    expect(MenuBarSpeedGauge.endAngle(forProgress: 0.5) == 90,
      "MenuBarSpeedGauge reaches 12:00 (90 deg) at 50%")
    expect(MenuBarSpeedGauge.endAngle(forProgress: 1.0) == -45,
      "MenuBarSpeedGauge ends at 4:30 (-45 deg), leaving bottom 90 deg open")
    for (prog, red, st) in [(0.0, false, SignalState.unknown), (0.5, false, .running), (1.0, false, .running), (0.75, true, .attention)] {
      let img = MenuBarSpeedGauge.makeImage(progress: prog, overdrive: prog == 1.0 ? 0.5 : 0, state: st, tintRed: red)
      expect(img.size == NSSize(width: 17, height: 17) && !img.isTemplate,
        "MenuBarSpeedGauge.makeImage returns 17x17 non-template image for progress \(prog)")
    }

    // 14. OrbConfig size clamping, presets, and Codable round-trip
    var orbCfg = OrbConfig()
    expect(orbCfg.size == OrbConfig.defaultSize && orbCfg.clampedSize == 168,
      "OrbConfig default size is 168")
    orbCfg.size = 40
    expect(orbCfg.clampedSize == OrbConfig.minSize, "OrbConfig clamps too-small size to minSize")
    orbCfg.size = 500
    expect(orbCfg.clampedSize == OrbConfig.maxSize, "OrbConfig clamps too-large size to maxSize")
    orbCfg.size = .nan
    expect(orbCfg.clampedSize == OrbConfig.defaultSize, "OrbConfig falls back to defaultSize for NaN")
    orbCfg.size = 216
    if let encoded = try? JSONEncoder().encode(orbCfg),
       let decoded = try? JSONDecoder().decode(OrbConfig.self, from: encoded) {
      expect(decoded.size == 216 && decoded.clampedSize == 216, "OrbConfig size round-trips via Codable")
    } else {
      expect(false, "OrbConfig should encode/decode cleanly")
    }
    expect(OrbConfig.sizePresets.allSatisfy { $0.value >= OrbConfig.minSize && $0.value <= OrbConfig.maxSize },
      "All OrbConfig size presets are within valid bounds")
    expect(OrbStyleKind.allCases.allSatisfy { !$0.descriptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty },
      "All OrbStyleKind values have non-empty descriptions")
    expect(OrbStyleKind.allCases.contains(.streetball) && OrbStyleKind.streetball.title == "街球唱跳",
      "OrbStyleKind includes streetball style")
    // Sample the loop seam as well as both dribbles. A step must never teleport a joint
    // or put the ball below the floor, even at phases between the authored poses.
    let opening = StreetballMotion.pose(cycle: 0)
    var previous = opening
    var smooth = true
    var aboveFloor = true
    for index in 1...480 {
      let pose = StreetballMotion.pose(cycle: Double(index) / 480)
      for (a, b) in [(previous.head, pose.head), (previous.hip, pose.hip),
                     (previous.lHand, pose.lHand), (previous.rHand, pose.rHand),
                     (previous.lFoot, pose.lFoot), (previous.rFoot, pose.rFoot),
                     (previous.ballPos, pose.ballPos)] {
        smooth = smooth && hypot(a.x - b.x, a.y - b.y) < 3
      }
      aboveFloor = aboveFloor && pose.ballPos.y + StreetballMotion.radius <= StreetballMotion.floorY + 0.001
      previous = pose
    }
    expect(smooth && previous.ballPos == opening.ballPos, "Streetball motion loops without jumps")
    expect(aboveFloor, "Basketball stays above the studio floor")
    for frame in [4.5, 21.5] {
      let bounce = StreetballMotion.pose(cycle: frame / 40)
      expect(bounce.ballBetweenLegs && abs(bounce.impact - 1) < 0.001,
             "Basketball touches down between the legs on beat \(frame)")
    }
    let clock = StreetballPhaseClock()
    clock.advance(to: 1, heat: 1, overdrive: 1, isActive: true, animating: true)
    clock.advance(to: 1.04, heat: 1, overdrive: 1, isActive: true, animating: true)
    let paused = clock.cyclePhase
    clock.advance(to: 2, heat: 0, overdrive: 0, isActive: false, animating: false)
    clock.advance(to: 100, heat: 0, overdrive: 0, isActive: false, animating: true)
    expect(paused > 0 && paused == clock.cyclePhase, "Streetball pause preserves phase")


    // 15. CharacterPackStore security allowlist, path validation, vendor mapping, and RigEvaluator math
    expect(CharacterPackConstants.isAllowedURL(URL(string: "https://github.com/zoefix/agent-speed/releases/download/characters/catalog.json")!),
      "Allows github.com HTTPS character catalog URL")
    expect(CharacterPackConstants.isAllowedURL(URL(string: "https://release-assets.githubusercontent.com/test/claude-3.zip")!),
      "Allows release-assets.githubusercontent.com HTTPS URL")
    expect(!CharacterPackConstants.isAllowedURL(URL(string: "http://github.com/zoefix/agent-speed/releases/download/characters/catalog.json")!),
      "Rejects non-HTTPS character URL")
    expect(!CharacterPackConstants.isAllowedURL(URL(string: "https://evil.example.com/claude-3.zip")!),
      "Rejects untrusted host character URL")
    expect(CharacterPackConstants.isSafeRelativePath("poses/idle/rig.json"), "Allows safe relative pack path")
    expect(!CharacterPackConstants.isSafeRelativePath("../escape/rig.json"), "Rejects path traversal")
    expect(!CharacterPackConstants.isSafeRelativePath("/etc/passwd"), "Rejects absolute path")
    expect(CharacterPackConstants.vendor(forModelFamily: "meta-llama/Llama-3.3-70B") == "meta", "Maps Llama family to meta")
    expect(CharacterPackConstants.vendor(forModelFamily: "doubao-pro-32k") == "bytedance", "Maps Doubao family to bytedance")
    expect(CharacterPackConstants.vendor(forModelFamily: "hunyuan-turbo") == "tencent", "Maps Hunyuan family to tencent")

    let validManifest = CharacterManifest(
      format: CharacterPackConstants.packFormat,
      version: 1,
      id: "claude",
      packVersion: 3,
      name: ["zh-Hans": "Claude 娘"],
      vendors: ["anthropic"],
      accent: "#D97757",
      artist: CharacterArtistCredit(name: "ZipZipPipe", url: "https://genderswapai.com/zh-CN/ai-gijinka/claude"),
      license: nil,
      minApp: nil,
      poses: ["idle": "poses/idle"],
      states: nil,
      preview: "preview.png"
    )
    do {
      try CharacterManifest.validate(validManifest, expectedID: "claude")
      expect(true, "Valid character manifest passes validation")
    } catch {
      expect(false, "Valid character manifest failed validation: \(error)")
    }
    let badManifest = CharacterManifest(
      format: CharacterPackConstants.packFormat,
      version: 1,
      id: "claude",
      packVersion: 3,
      name: ["zh-Hans": "Claude 娘"],
      vendors: ["anthropic"],
      accent: "#D97757",
      artist: nil,
      license: nil,
      minApp: nil,
      poses: ["idle": "../evil"],
      states: nil,
      preview: "preview.png"
    )
    do {
      try CharacterManifest.validate(badManifest, expectedID: "claude")
      expect(false, "Traversal manifest must be rejected")
    } catch {
      expect(true, "Traversal manifest is rejected")
    }

    let sampleRig = RigDocument(
      format: "agent-speed-character",
      version: 1,
      canvas: [100, 100],
      atlas: RigAtlasInfo(file: "atlas.png", size: [100, 100]),
      landmarks: RigLandmarks(face: [40, 10, 60, 30], feet: [50, 100], torsoLength: 30, objectSide: "left"),
      bones: [RigBone(name: "root", parent: nil, pivot: [50, 100])],
      params: [RigParam(id: "PosX", min: -1, max: 1, default: 0)],
      drivers: [RigDriver(param: "PosX", bone: "root", channel: "x", keys: [[-1, -10], [1, 10]])],
      physics: [],
      partDrivers: [RigPartDriver(param: "PosX", part: "body", keys: [[0, 1], [1, 0.25]])],
      parts: [RigPart(name: "body", tag: "body", order: 0, vertices: [10, 20], uv: [10, 20], triangles: [], influences: 1, bones: [0], weights: [1])]
    )
    let evaluator = RigEvaluator(doc: sampleRig)
    let worlds = evaluator.computeWorldMatrices(params: ["PosX": 0.5])
    let moved = evaluator.skinVertex(sampleRig.parts[0], vertexIndex: 0, worlds: worlds)
    expect(abs(moved.x - 15) < 0.001 && abs(moved.y - 20) < 0.001, "RigEvaluator skins bone translation accurately")
    expect(abs(evaluator.partOpacity(name: "body", params: ["PosX": 0.5]) - 0.625) < 0.001,
      "RigEvaluator interpolates partDrivers opacity accurately")

    // 16. AppUpdater version comparison, SHA-256 parsing, and URL allowlist
    expect(AppUpdateConstants.normalizeVersion("v2.1.0") == "2.1.0", "Strips leading v")
    expect(AppUpdateConstants.normalizeVersion("V2.1.0-beta.1") == "2.1.0", "Strips prerelease suffix")
    expect(AppUpdateConstants.isNewerVersion(remote: "v2.1.0", than: "2.0.0"), "2.1.0 > 2.0.0")
    expect(AppUpdateConstants.isNewerVersion(remote: "v2.10.0", than: "2.2.9"), "2.10.0 > 2.2.9 numeric")
    expect(!AppUpdateConstants.isNewerVersion(remote: "v2.0.0", than: "2.0.0"), "2.0.0 not newer than 2.0.0")
    expect(!AppUpdateConstants.isNewerVersion(remote: "v1.9.9", than: "2.0.0"), "1.9.9 not newer than 2.0.0")
    let sampleSHA = "38bb84cc1b7ce84b259c2b6a40a73c5e0ca6c2b29b2d24b4b26a39848777e91f"
    expect(AppUpdateConstants.extractSHA256(from: "SHA256: \(sampleSHA)") == sampleSHA,
      "Extracts SHA256 from release notes")
    expect(AppUpdateConstants.extractSHA256(from: "no hash here") == nil,
      "Returns nil when no SHA256 present")
    expect(AppUpdateConstants.isAllowedURL(AppUpdateConstants.latestReleaseAPI),
      "Allows api.github.com HTTPS")
    expect(!AppUpdateConstants.isAllowedURL(URL(string: "https://example.com/app.zip")!),
      "Rejects untrusted update download host")

    // 17. EffectsIntensity reduce-motion cap & descriptions
    expect(EffectsIntensity.full.effectiveMultiplier(reduceMotion: false) == 1.75, "Full intensity multiplier is 1.75")
    expect(EffectsIntensity.full.effectiveMultiplier(reduceMotion: true) == EffectsIntensity.subtle.multiplier,
      "Reduce Motion caps full intensity at subtle")
    expect(EffectsIntensity.off.effectiveMultiplier(reduceMotion: true) == 0, "Off stays 0 under Reduce Motion")
    expect(EffectsIntensity.allCases.allSatisfy { !$0.descriptionText.isEmpty },
      "All EffectsIntensity values have descriptions")

    // 18. CharacterEffectsModel 20 tok/s activation & band ramp
    let fxIdle = CharacterEffectsModel.evaluate(liveValue: 19.9, metric: .outputSpeed, redline: 2000)
    expect(!fxIdle.active && fxIdle.band == "idle" && fxIdle.heat == 0,
      "Character stays idle below 20 tok/s")
    let fx20 = CharacterEffectsModel.evaluate(liveValue: 20.0, metric: .outputSpeed, redline: 2000)
    expect(fx20.active && fx20.band == "cruise" && fx20.heat >= 0.38,
      "Character activates effects immediately at 20 tok/s even with high redline")
    let fxBoost = CharacterEffectsModel.evaluate(liveValue: 150.0, metric: .outputSpeed, redline: 2000)
    expect(fxBoost.active && fxBoost.band == "boost" && fxBoost.heat > fx20.heat,
      "Character escalates to boost band at 150 tok/s")
    let fxRedline = CharacterEffectsModel.evaluate(liveValue: 2200.0, metric: .outputSpeed, redline: 2000)
    expect(fxRedline.active && fxRedline.band == "redline" && fxRedline.heat == 1.0 && fxRedline.overdrive > 0,
      "Character hits redline with overdrive above redline")

    // 19. CompanionMotionDriver BPM ramp & safe pose-swap gate
    let bIdle = CompanionMotionDriver.bpm(forBand: "idle", heat: 0, overdrive: 0)
    let bCruise = CompanionMotionDriver.bpm(forBand: "cruise", heat: 0.4, overdrive: 0)
    let bBoost = CompanionMotionDriver.bpm(forBand: "boost", heat: 0.65, overdrive: 0)
    let bOver = CompanionMotionDriver.bpm(forBand: "overdrive", heat: 0.85, overdrive: 0)
    let bRed = CompanionMotionDriver.bpm(forBand: "redline", heat: 1.0, overdrive: 0.4)
    expect(bIdle == 56 && bIdle < bCruise && bCruise < bBoost && bBoost < bOver && bOver < bRed && bRed >= 138,
      "Character beat clock ramps 56 -> 140+ BPM across speed bands")

    var driver = CompanionMotionDriver()
    let notReady = driver.nextFrame(
      time: 1.0, dt: 0.05, heat: 0.9, overdrive: 0.2, isActive: true,
      band: "redline", targetPoseReady: false, availableParams: [], objectSide: "left", pointerOffset: nil
    )
    expect(!notReady.swapNeeded && notReady.pendingBand == "redline",
      "Pose swap waits until target pose assets finish loading")
    var swapped = false
    for step in 0..<10 {
      let f = driver.nextFrame(
        time: 1.0 + Double(step) * 0.04, dt: 0.04, heat: 0.9, overdrive: 0.2, isActive: true,
        band: "redline", targetPoseReady: true, availableParams: [], objectSide: "left", pointerOffset: nil
      )
      if f.swapNeeded { swapped = true; break }
    }
    expect(swapped, "Pose swap executes cleanly at 0.20s edge-on once target pose is ready")

    print("PASS: \(checks) Agent Speed feature checks")
  }
}
