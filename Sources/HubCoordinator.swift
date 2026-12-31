import Foundation
import SwiftUI
import Combine

@MainActor final class HubSettings: ObservableObject {
  @Published var appearance: AppearanceMode { didSet { save() } }
  let blurStyle: BlurStylePreset = .prismGlow
  @Published var blurStrength: Double { didSet { save() } }
  @Published var metric: OrbMetricKind { didSet { save() } }
  @Published var outputRedline: Double { didSet { save() } }
  @Published var totalRedline: Double { didSet { save() } }
  @Published var selectedThemeID: String { didSet { save() } }
  @Published var customThemes: [SpeedTitleTheme] { didSet { save() } }
  @Published var effectsIntensity: EffectsIntensity { didSet { save() } }
  @Published var effectsPulsesEnabled: Bool { didSet { save() } }
  @Published var effectsPeaksEnabled: Bool { didSet { save() } }
  @Published var currencyCode: String { didSet { save() } }
  @Published var networkEnabled: Bool { didSet { save() } }
  @Published var autoDownloadCharacters: Bool { didSet { save() } }

  @Published var enabledSources: Set<String> { didSet { save() } }
  @Published var subscriptionExcludedSources: Set<String> { didSet { save() } }
  @Published var customSourceFolders: [String: [String]] { didSet { save() } }

  @Published var menuBarShowSpeed: Bool { didSet { save() } }
  @Published var menuBarShowCost: Bool { didSet { save() } }
  @Published var menuBarShowTraffic: Bool { didSet { save() } }
  @Published var menuBarShowSystem: Bool { didSet { save() } }

  @Published var orbs: [OrbConfig] { didSet { save() } }

  @Published var lanEnabled: Bool { didSet { save() } }
  @Published var lanPort: Int { didSet { save() } }
  @Published var lanAccessKey: String { didSet { save() } }

  private let defaults = UserDefaults.standard
  private var loading = true

  init() {
    appearance = AppearanceMode(rawValue: defaults.string(forKey: "hub.appearance") ?? "") ?? .auto
    blurStrength = defaults.object(forKey: "hub.blurStrength") as? Double ?? 1.0
    metric = OrbMetricKind(rawValue: defaults.string(forKey: "hub.metric") ?? "") ?? .outputSpeed
    outputRedline = defaults.object(forKey: "hub.outputRedline") as? Double ?? 2000.0
    totalRedline = defaults.object(forKey: "hub.totalRedline") as? Double ?? 2_000_000.0
    selectedThemeID = defaults.string(forKey: "hub.themeID") ?? "vehicles"
    if let data = defaults.data(forKey: "hub.customThemes"),
       let decoded = try? JSONDecoder().decode([SpeedTitleTheme].self, from: data) {
      customThemes = decoded
    } else {
      customThemes = []
    }
    effectsIntensity = EffectsIntensity(rawValue: defaults.string(forKey: "hub.effects") ?? "") ?? .normal
    effectsPulsesEnabled = defaults.object(forKey: "hub.effects.pulses") as? Bool ?? true
    effectsPeaksEnabled = defaults.object(forKey: "hub.effects.peaks") as? Bool ?? true
    currencyCode = defaults.string(forKey: "hub.currency") ?? "USD"
    networkEnabled = defaults.object(forKey: "hub.networkEnabled") as? Bool ?? true
    autoDownloadCharacters = defaults.object(forKey: "hub.autoDownloadCharacters") as? Bool ?? true

    if let saved = defaults.array(forKey: "hub.enabledSources") as? [String] {
      enabledSources = Set(saved)
    } else {
      enabledSources = Set(AgentSource.allCases.map(\.rawValue))
    }
    if let saved = defaults.array(forKey: "hub.subExcluded") as? [String] {
      subscriptionExcludedSources = Set(saved)
    } else {
      subscriptionExcludedSources = []
    }
    customSourceFolders = (defaults.dictionary(forKey: "hub.customFolders") as? [String: [String]]) ?? [:]

    menuBarShowSpeed = defaults.object(forKey: "hub.mb.speed") as? Bool ?? true
    menuBarShowCost = defaults.object(forKey: "hub.mb.cost") as? Bool ?? false
    menuBarShowTraffic = defaults.object(forKey: "hub.mb.traffic") as? Bool ?? false
    menuBarShowSystem = defaults.object(forKey: "hub.mb.system") as? Bool ?? false

    if let data = defaults.data(forKey: "hub.orbs"),
       let decoded = try? JSONDecoder().decode([OrbConfig].self, from: data), !decoded.isEmpty {
      orbs = decoded
    } else {
      orbs = [OrbConfig(name: "全部来源", style: .led, metric: .outputSpeed)]
    }

    lanEnabled = defaults.bool(forKey: "hub.lan.enabled")
    lanPort = defaults.object(forKey: "hub.lan.port") as? Int ?? 47821
    lanAccessKey = defaults.string(forKey: "hub.lan.key") ?? ""
    loading = false
  }

  var activeTheme: SpeedTitleTheme {
    SpeedTitleTheme.theme(id: selectedThemeID, custom: customThemes)
  }

  var enabledSourceSet: Set<AgentSource> {
    Set(enabledSources.compactMap { AgentSource(rawValue: $0) })
  }

  var subscriptionExcludedSet: Set<AgentSource> {
    Set(subscriptionExcludedSources.compactMap { AgentSource(rawValue: $0) })
  }

  func currentRedline(for m: OrbMetricKind? = nil) -> Double {
    switch m ?? metric {
    case .outputSpeed: return max(50, outputRedline)
    case .totalThroughput: return max(20_000, totalRedline)
    case .costPerSec: return 0.5
    }
  }

  func save() {
    guard !loading else { return }
    defaults.set(appearance.rawValue, forKey: "hub.appearance")
    defaults.set(blurStrength, forKey: "hub.blurStrength")
    defaults.set(metric.rawValue, forKey: "hub.metric")
    defaults.set(outputRedline, forKey: "hub.outputRedline")
    defaults.set(totalRedline, forKey: "hub.totalRedline")
    defaults.set(selectedThemeID, forKey: "hub.themeID")
    if let data = try? JSONEncoder().encode(customThemes) { defaults.set(data, forKey: "hub.customThemes") }
    defaults.set(effectsIntensity.rawValue, forKey: "hub.effects")
    defaults.set(effectsPulsesEnabled, forKey: "hub.effects.pulses")
    defaults.set(effectsPeaksEnabled, forKey: "hub.effects.peaks")
    defaults.set(currencyCode, forKey: "hub.currency")
    defaults.set(networkEnabled, forKey: "hub.networkEnabled")
    defaults.set(autoDownloadCharacters, forKey: "hub.autoDownloadCharacters")
    defaults.set(Array(enabledSources), forKey: "hub.enabledSources")
    defaults.set(Array(subscriptionExcludedSources), forKey: "hub.subExcluded")
    defaults.set(customSourceFolders, forKey: "hub.customFolders")
    defaults.set(menuBarShowSpeed, forKey: "hub.mb.speed")
    defaults.set(menuBarShowCost, forKey: "hub.mb.cost")
    defaults.set(menuBarShowTraffic, forKey: "hub.mb.traffic")
    defaults.set(menuBarShowSystem, forKey: "hub.mb.system")
    if let data = try? JSONEncoder().encode(orbs) { defaults.set(data, forKey: "hub.orbs") }
    defaults.set(lanEnabled, forKey: "hub.lan.enabled")
    defaults.set(lanPort, forKey: "hub.lan.port")
    defaults.set(lanAccessKey, forKey: "hub.lan.key")
  }
}

@MainActor final class HubCoordinator: ObservableObject {
  var settings = HubSettings()
  let pricing = PricingCatalog.shared
  let currency = CurrencyCatalog.shared
  let characterStore = CharacterPackStore.shared
  let updater = AppUpdater.shared
  let historyStore = HistoryStore()
  let quotaMonitor = QuotaMonitor()
  let lanServer = LanFeedServer()

  private let scanner = MultiSourceScanner()
  private let speedEngine = MultiAgentSpeedEngine()
  private let trafficSampler = NetworkTrafficSampler()
  private let systemSampler = SystemUsageSampler()
  private let scanQueue = DispatchQueue(label: "local.codexsignal.hubscan", qos: .utility)

  private var scanTimer: Timer?
  private var tickTimer: Timer?
  private var isPausedForSleep = false
  private var scanBusy = false
  private var latestBatch = MultiSourceScanBatch(detectedSources: [], agents: [:], newResponses: [])
  private var cachedTodayBySource: [AgentSource: DailySourceStats] = [:]
  private var cachedBaselines: [String: Double] = [:]
  private var cachedQuotas: [AgentSource: [QuotaWindowReading]] = [:]
  private var lastQuotaRefresh = Date.distantPast
  private var cachedPeakTPS: Double = 0
  private var cachedDayKey: String = ""
  private var lastPerfPersist = Date.distantPast
  private var heatSpring = SpeedHeatSpring()
  private var tierTracker = EffectTierTracker()
  private var titleTracker = TitleLadderTracker()
  private var trafficLightTracker = HubTrafficLightTracker()
  private var lastTickDate = Date()
  private var lastPublishedIdle = false
  private var lastIdlePublishAt = Date.distantPast
  private var lastIdleScanAt = Date.distantPast

  @Published private(set) var outputTPS: Double = 0
  @Published private(set) var totalTPS: Double = 0
  @Published private(set) var costPerSecUSD: Double = 0
  @Published private(set) var todayCostUSD: Double = 0
  @Published private(set) var todayTokens: Int = 0
  @Published private(set) var todayOutputTokens: Int = 0
  @Published private(set) var todayRequests: Int = 0
  @Published private(set) var dailyPeakTPS: Double = 0
  @Published private(set) var recordFlash: Bool = false
  @Published private(set) var pulseFlash: Bool = false
  @Published private(set) var isPreviewingEffects: Bool = false
  @Published private(set) var previewProgress: Double = 0
  @Published private(set) var previewOutputTPS: Double = 0
  @Published private(set) var previewHeat: Double = 0
  @Published private(set) var previewOverdrive: Double = 0
  @Published private(set) var previewTier: EffectTier = .idle
  @Published private(set) var previewTitleLevel: Int = 0
  private var previewTimer: Timer? = nil
  private var previewStartedAt: Date? = nil
  private var previewDidPulse = false
  private var previewDidPeak = false
  private var hasBaselineRequests = false
  @Published private(set) var activeAgentCount: Int = 0
  @Published private(set) var estimatedShare: Double = 0
  @Published private(set) var agents: [AgentLiveSnapshot] = []
  @Published private(set) var standbyAgents: [AgentLiveSnapshot] = []
  @Published private(set) var trafficLightSnapshots: [SignalSnapshot] = []
  @Published private(set) var sourceSummaries: [SourceLiveSummary] = []
  @Published private(set) var detectedSources: Set<AgentSource> = []
  @Published private(set) var history1m: [SpeedHistoryPoint] = []
  @Published private(set) var overallPerfScore: PerfScoreResult?
  @Published private(set) var traffic = TrafficSnapshot()
  @Published private(set) var systemUsage = SystemUsageSnapshot()
  @Published private(set) var smoothHeat: Double = 0
  @Published private(set) var smoothOverdrive: Double = 0
  @Published private(set) var effectTier: EffectTier = .idle
  @Published private(set) var titleLevel: Int = 0

  @Published var isDashboardVisible: Bool = false
  @Published var areOrbsVisible: Bool = false
  @Published var historyFilterSource: AgentSource? = nil

  var onOpenHistory: ((AgentSource?) -> Void)?
  var onOpenShare: (() -> Void)?
  var onOpenSettings: (() -> Void)?
  var onToggleTrafficLight: (() -> Void)?
  var onToggleOrbs: (() -> Void)?
  var onToggleBoard: (() -> Void)?
  var onAddOrb: (() -> Void)?
  var onOrbsChanged: (() -> Void)?

  private var settingsSub: AnyCancellable?

  init() {
    settingsSub = settings.objectWillChange.sink { [weak self] _ in
      DispatchQueue.main.async {
        self?.syncNetworkServices()
        self?.onOrbsChanged?()
      }
    }
  }

  func start() {
    guard scanTimer == nil else { return }
    isPausedForSleep = false
    syncNetworkServices()
    refreshHistoryCache()
    triggerScan()
    let sTimer = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.triggerScan() }
    }
    sTimer.tolerance = 0.3
    scanTimer = sTimer
    RunLoop.main.add(sTimer, forMode: .common)

    let tTimer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.performTick() }
    }
    tTimer.tolerance = 0.15
    tickTimer = tTimer
    RunLoop.main.add(tTimer, forMode: .common)
    performTick()
  }

  func pauseForSleep() {
    isPausedForSleep = true
    scanTimer?.invalidate(); scanTimer = nil
    tickTimer?.invalidate(); tickTimer = nil
  }

  func resumeFromSleep() {
    guard isPausedForSleep else { return }
    lastTickDate = Date()
    start()
  }

  func stop() {
    isPausedForSleep = false
    scanTimer?.invalidate(); scanTimer = nil
    tickTimer?.invalidate(); tickTimer = nil
    lanServer.stop()
  }

  private func refreshHistoryCache() {
    let history = self.historyStore
    let day = HistoryStore.dayKey(for: Date())
    let agentsCopy = latestBatch.agents
    scanQueue.async { [weak self] in
      let today = history.todayBySource(day: day)
      let peak = history.todayPeakTPS(day: day)
      var baselines: [String: Double] = [:]
      for (_, st) in agentsCopy {
        if let m = st.model, !m.isEmpty {
          let key = "\(st.source.rawValue):\(m)"
          if baselines[key] == nil, let b = history.baseline14dPerfScore(source: st.source, model: m, today: day) {
            baselines[key] = b
          }
        }
      }
      DispatchQueue.main.async {
        guard let self else { return }
        self.cachedDayKey = day
        self.cachedTodayBySource = today
        self.cachedPeakTPS = peak
        self.cachedBaselines = baselines
      }
    }
  }

  func syncNetworkServices() {
    currency.syncIfNeeded(networkEnabled: settings.networkEnabled, selectedCode: settings.currencyCode)
    let port = UInt16(max(1024, min(65535, settings.lanPort)))
    lanServer.configure(
      enabled: settings.lanEnabled,
      networkEnabled: settings.networkEnabled,
      port: port,
      accessKey: settings.lanAccessKey
    )
  }

  func triggerScan() {
    guard !scanBusy, !isPausedForSleep else { return }
    let now = Date()
    // When completely idle with no visible dashboard/orbs, relax background scans to every 4s.
    if lastPublishedIdle && !isDashboardVisible && !areOrbsVisible {
      if now.timeIntervalSince(lastIdleScanAt) < 4.0 { return }
      lastIdleScanAt = now
    }
    scanBusy = true
    let enabled = settings.enabledSourceSet
    let folders = settings.customSourceFolders
    let scanner = self.scanner
    let history = self.historyStore
    let pricing = self.pricing
    let quota = self.quotaMonitor
    let day = HistoryStore.dayKey(for: now)
    let needDayReload = (day != cachedDayKey)

    scanQueue.async { [weak self] in
      let (batch, updatedToday, updatedPeak, updatedBaselines): (MultiSourceScanBatch, [AgentSource: DailySourceStats]?, Double?, [String: Double]?) = autoreleasepool {
        let batch = scanner.scan(enabledSources: enabled, customFolders: folders, now: now)
        var uToday: [AgentSource: DailySourceStats]?
        var uPeak: Double?
        var uBaselines: [String: Double]?
        if !batch.newResponses.isEmpty {
          history.ingest(responses: batch.newResponses, pricing: pricing)
          quota.record(responses: batch.newResponses, pricing: pricing, now: now)
        }
        if !batch.newResponses.isEmpty || needDayReload {
          uToday = history.todayBySource(day: day)
          uPeak = history.todayPeakTPS(day: day)
          var baselines: [String: Double] = [:]
          for (_, st) in batch.agents {
            if let m = st.model, !m.isEmpty {
              let key = "\(st.source.rawValue):\(m)"
              if baselines[key] == nil, let b = history.baseline14dPerfScore(source: st.source, model: m, today: day) {
                baselines[key] = b
              }
            }
          }
          uBaselines = baselines
        }
        return (batch, uToday, uPeak, uBaselines)
      }
      DispatchQueue.main.async {
        guard let self else { return }
        self.scanBusy = false
        self.latestBatch = batch
        self.detectedSources = batch.detectedSources
        if let updatedToday { self.cachedTodayBySource = updatedToday; self.cachedDayKey = day }
        if let updatedPeak { self.cachedPeakTPS = updatedPeak }
        if let updatedBaselines { self.cachedBaselines = updatedBaselines }
        if !batch.newResponses.isEmpty { self.lastQuotaRefresh = .distantPast }
      }
    }
  }

  func performTick() {
    guard !isPausedForSleep else { return }
    let now = Date()
    let dt = max(0.05, min(2.0, now.timeIntervalSince(lastTickDate)))
    lastTickDate = now

    if now.timeIntervalSince(lastQuotaRefresh) >= 5.0 {
      cachedQuotas = quotaMonitor.readings(detectedSources: latestBatch.detectedSources, now: now)
      lastQuotaRefresh = now
    }
    let quotas = cachedQuotas
    let out = speedEngine.tick(
      agents: latestBatch.agents,
      detectedSources: latestBatch.detectedSources,
      enabledSources: settings.enabledSourceSet,
      subscriptionExcluded: settings.subscriptionExcludedSet,
      pricing: pricing,
      todayBySource: cachedTodayBySource,
      baselineScores: cachedBaselines,
      initialPeakTPS: cachedPeakTPS,
      quotas: quotas,
      now: now
    )

    let metricVal: Double = {
      switch settings.metric {
      case .outputSpeed: return out.overallOutputTPS
      case .totalThroughput: return out.overallTotalTPS
      case .costPerSec: return out.overallCostPerSecUSD
      }
    }()
    let redline = settings.currentRedline()
    heatSpring.step(targetValue: metricVal, redline: redline, dt: dt)
    let nextTier = tierTracker.update(value: metricVal, redline: redline, now: now)
    let nextTitle = titleTracker.update(value: metricVal, redline: redline, now: now)

    let nextTrafficSnapshots = trafficLightTracker.update(
      activeAgents: out.agents,
      standbyAgents: out.standbyAgents,
      now: now
    )
    let trafficStateChanged = nextTrafficSnapshots.count != trafficLightSnapshots.count
      || zip(nextTrafficSnapshots, trafficLightSnapshots).contains { lhs, rhs in
        lhs.id != rhs.id || lhs.state != rhs.state || abs((lhs.outputTokensPerSecond ?? -1) - (rhs.outputTokensPerSecond ?? -1)) > 0.5
      }

    let completelyIdle = out.activeAgentCount == 0
      && out.overallOutputTPS == 0
      && heatSpring.heat == 0
      && heatSpring.overdrive == 0
      && nextTier == effectTier
      && nextTitle == titleLevel
      && !out.didBeatDailyRecord
      && !trafficStateChanged
      && trafficLightSnapshots.allSatisfy({ $0.state != .running })

    // When idle with no visible dashboard/orbs, skip publishing unchanged values to keep CPU near 0%.
    if completelyIdle && lastPublishedIdle && !isDashboardVisible && !areOrbsVisible && !settings.menuBarShowTraffic && !settings.menuBarShowSystem {
      if now.timeIntervalSince(lastIdlePublishAt) < 10.0 {
        return
      }
    }
    lastPublishedIdle = completelyIdle
    if completelyIdle { lastIdlePublishAt = now }

    outputTPS = out.overallOutputTPS
    totalTPS = out.overallTotalTPS
    costPerSecUSD = out.overallCostPerSecUSD
    estimatedShare = out.estimatedShare
    activeAgentCount = out.activeAgentCount
    agents = out.agents
    standbyAgents = out.standbyAgents
    if trafficStateChanged {
      trafficLightSnapshots = nextTrafficSnapshots
    }
    sourceSummaries = out.sourceSummaries
    history1m = out.overallHistory1m
    overallPerfScore = out.overallPerfScore
    dailyPeakTPS = out.dailyPeakTPS
    if out.didBeatDailyRecord && settings.effectsPeaksEnabled {
      triggerPeakCelebration()
    }

    let nextRequests = out.sourceSummaries.reduce(0) { $0 + $1.todayRequests }
    if hasBaselineRequests && nextRequests > todayRequests && settings.effectsPulsesEnabled {
      triggerResponsePulse()
    }
    hasBaselineRequests = true

    todayCostUSD = out.sourceSummaries.reduce(0.0) { $0 + $1.todayCostUSD }
    todayTokens = out.sourceSummaries.reduce(0) { $0 + $1.todayTotalTokens }
    todayOutputTokens = out.sourceSummaries.reduce(0) { $0 + $1.todayOutputTokens }
    todayRequests = nextRequests

    if !out.agents.isEmpty && now.timeIntervalSince(lastPerfPersist) >= 30 {
      lastPerfPersist = now
      let day = HistoryStore.dayKey(for: now)
      let samples = out.agents.compactMap { a -> (AgentSource, String, Double)? in
        guard let s = a.perfScore?.score, let m = a.model, !m.isEmpty else { return nil }
        return (a.source, m, s)
      }
      if !samples.isEmpty {
        let history = self.historyStore
        scanQueue.async {
          for (src, model, score) in samples {
            history.recordPerfSample(day: day, source: src, model: model, score: score)
          }
        }
      }
    }

    if abs(smoothHeat - heatSpring.heat) > 0.0005 || (heatSpring.heat == 0 && smoothHeat != 0) {
      smoothHeat = heatSpring.heat
    }
    if abs(smoothOverdrive - heatSpring.overdrive) > 0.0005 || (heatSpring.overdrive == 0 && smoothOverdrive != 0) {
      smoothOverdrive = heatSpring.overdrive
    }
    if effectTier != nextTier { effectTier = nextTier }
    if titleLevel != nextTitle { titleLevel = nextTitle }

    if isDashboardVisible || settings.menuBarShowTraffic || areOrbsVisible {
      traffic = trafficSampler.sample(now: now, historyStore: historyStore)
    }
    let observingSystem = isDashboardVisible || settings.menuBarShowSystem
    if observingSystem {
      systemUsage = systemSampler.sampleIfObserved(isObserved: true, now: now)
    }

    // Update LAN payload (numbers only)
    if settings.lanEnabled && settings.networkEnabled {
      var bySource: [String: Double] = [:]
      for s in out.sourceSummaries where s.outputTPS > 0 {
        bySource[s.source.rawValue] = (s.outputTPS * 10).rounded() / 10
      }
      let payload = LanFeedServer.FramePayload(
        version: 1,
        hostName: Host.current().localizedName ?? "Mac",
        timestampMs: Int64(now.timeIntervalSince1970 * 1000),
        outputTPS: (out.overallOutputTPS * 10).rounded() / 10,
        estimatedShare: (out.estimatedShare * 1000).rounded() / 1000,
        activeAgents: out.activeAgentCount,
        bySource: bySource,
        history1m: out.overallHistory1m.suffix(120).map { ($0.outputTPS * 10).rounded() / 10 }
      )
      lanServer.updatePayload(payload)
    }
  }

  func metricValue(for metric: OrbMetricKind, orb: OrbConfig? = nil) -> Double {
    if isPreviewingEffects {
      switch metric {
      case .outputSpeed: return previewOutputTPS
      case .totalThroughput: return previewOutputTPS * 1_100
      case .costPerSec: return previewOutputTPS * 0.00045
      }
    }
    guard let orb, !orb.sources.isEmpty else {
      switch metric {
      case .outputSpeed: return outputTPS
      case .totalThroughput: return totalTPS
      case .costPerSec: return costPerSecUSD
      }
    }
    let filtered = sourceSummaries.filter { orb.includes(source: $0.source) }
    switch metric {
    case .outputSpeed: return filtered.reduce(0.0) { $0 + $1.outputTPS }
    case .totalThroughput: return filtered.reduce(0.0) { $0 + $1.totalTPS }
    case .costPerSec: return filtered.reduce(0.0) { $0 + $1.costPerSecUSD }
    }
  }

  func orbTodayCostUSD(orb: OrbConfig) -> Double {
    if orb.sources.isEmpty { return todayCostUSD }
    return sourceSummaries.filter { orb.includes(source: $0.source) }.reduce(0.0) { $0 + $1.todayCostUSD }
  }

  func orbPerfScore(orb: OrbConfig) -> PerfScoreResult? {
    let pool = agents.filter { orb.includes(source: $0.source) }
    return pool.compactMap(\.perfScore).max { ($0.score ?? 0) < ($1.score ?? 0) }
  }

  func orbFastestVendor(orb: OrbConfig) -> String {
    if let pinned = orb.pinnedVendor, !pinned.isEmpty { return pinned }
    if let top = agents.first(where: { orb.includes(source: $0.source) }) {
      if let m = top.model, let familyVendor = CharacterPackConstants.vendor(forModelFamily: m) {
        return familyVendor
      }
      return pricing.vendor(for: top.model, fallbackSource: top.source)
    }
    return "anthropic"
  }

  func orbCharacterPack(orb: OrbConfig) -> InstalledCharacterPack? {
    if let pinnedID = orb.pinnedCharacterID, !pinnedID.isEmpty,
       let exact = characterStore.installedPacks[pinnedID] {
      return exact
    }
    let livePool = agents.filter { orb.includes(source: $0.source) && ($0.outputTPS ?? 0) > 0 }
    if !livePool.isEmpty {
      var byVendor: [String: Double] = [:]
      for agent in livePool {
        let vendor = agent.model.flatMap(CharacterPackConstants.vendor(forModelFamily:))
          ?? pricing.vendor(for: agent.model, fallbackSource: agent.source)
        byVendor[vendor, default: 0] += (agent.outputTPS ?? 0)
      }
      for (vendor, _) in byVendor.sorted(by: { $0.value > $1.value }) {
        if let pack = characterStore.installedPack(forVendor: vendor) {
          return pack
        }
      }
    }
    if let pinnedVendor = orb.pinnedVendor, !pinnedVendor.isEmpty,
       let pack = characterStore.installedPack(forVendor: pinnedVendor) {
      return pack
    }
    return characterStore.installedList.first
  }

  func triggerCharacterAutoDownloadIfNeeded() {
    guard settings.networkEnabled, settings.autoDownloadCharacters else { return }
    let hasCharacterOrb = settings.orbs.contains { $0.style == .character }
    guard hasCharacterOrb else { return }
    let preferred = settings.orbs
      .filter { $0.style == .character }
      .map { orbFastestVendor(orb: $0) }
    characterStore.startAutoDownloadIfNeeded(preferredVendors: preferred, networkEnabled: settings.networkEnabled)
  }

  func formatMoney(usd: Double, perSecond: Bool = false) -> String {
    currency.format(usd: usd, code: settings.currencyCode, perSecond: perSecond)
  }

  var activeHeat: Double { isPreviewingEffects ? previewHeat : smoothHeat }
  var activeOverdrive: Double { isPreviewingEffects ? previewOverdrive : smoothOverdrive }
  var activeTier: EffectTier { isPreviewingEffects ? previewTier : effectTier }
  var activeTitleLevel: Int { isPreviewingEffects ? previewTitleLevel : titleLevel }

  func effectiveEffectsMultiplier(reduceMotion: Bool) -> Double {
    settings.effectsIntensity.effectiveMultiplier(reduceMotion: reduceMotion)
  }

  func triggerResponsePulse() {
    guard settings.effectsIntensity != .off else { return }
    pulseFlash = false
    DispatchQueue.main.async { [weak self] in
      self?.pulseFlash = true
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.15) { [weak self] in
      self?.pulseFlash = false
    }
  }

  func triggerPeakCelebration() {
    guard settings.effectsIntensity != .off else { return }
    recordFlash = false
    DispatchQueue.main.async { [weak self] in
      self?.recordFlash = true
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in
      self?.recordFlash = false
    }
  }

  func startEffectsPreview() {
    stopEffectsPreview()
    isPreviewingEffects = true
    previewProgress = 0
    previewStartedAt = Date()
    previewDidPulse = false
    previewDidPeak = false
    let duration = 9.0
    let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
      Task { @MainActor [weak self] in
        guard let self = self, let start = self.previewStartedAt else { return }
        let elapsed = Date().timeIntervalSince(start)
        let p = min(1.0, elapsed / duration)
        self.previewProgress = p
        let redline = self.settings.currentRedline(for: .outputSpeed)
        // Smooth sweep: idle -> cruise -> boost -> overdrive -> redline -> settle back
        let mult: Double
        if p < 0.14 {
          mult = (p / 0.14) * 0.12
        } else if p < 0.72 {
          let k = (p - 0.14) / 0.58
          mult = 0.12 + k * 1.18
        } else if p < 0.86 {
          mult = 1.30 - ((p - 0.72) / 0.14) * 0.45
        } else {
          mult = 0.85 * (1.0 - (p - 0.86) / 0.14)
        }
        let tps = max(0, redline * mult)
        self.previewOutputTPS = tps
        self.previewHeat = SpeedHeatSpring.rawHeat(value: tps, redline: redline)
        self.previewOverdrive = SpeedHeatSpring.rawOverdrive(value: tps, redline: redline)
        self.previewTier = EffectTierTracker().evaluate(value: tps, redline: redline)
        self.previewTitleLevel = tps < 0.5 ? 0 : min(13, max(1, Int((mult * 10.5).rounded())))

        if p >= 0.52 && !self.previewDidPulse && self.settings.effectsPulsesEnabled {
          self.previewDidPulse = true
          self.triggerResponsePulse()
        }
        if p >= 0.70 && !self.previewDidPeak && self.settings.effectsPeaksEnabled {
          self.previewDidPeak = true
          self.triggerPeakCelebration()
        }
        if p >= 1.0 {
          self.stopEffectsPreview()
        }
      }
    }
    RunLoop.main.add(timer, forMode: .common)
    previewTimer = timer
  }

  func stopEffectsPreview() {
    previewTimer?.invalidate()
    previewTimer = nil
    previewStartedAt = nil
    isPreviewingEffects = false
    previewProgress = 0
    previewOutputTPS = 0
    previewHeat = 0
    previewOverdrive = 0
    previewTier = .idle
    previewTitleLevel = 0
  }

  var currentTitleText: String {
    settings.activeTheme.label(for: activeTitleLevel)
  }

  func addOrb(style: OrbStyleKind = .led) {
    let idx = settings.orbs.count + 1
    settings.orbs.append(OrbConfig(name: "仪表 #\(idx)", style: style, metric: settings.metric))
  }

  func removeOrb(id: UUID) {
    guard settings.orbs.count > 1 else { return }
    settings.orbs.removeAll { $0.id == id }
  }

  func clearHistory() {
    historyStore.clearAll()
    dailyPeakTPS = 0
    todayCostUSD = 0
    todayTokens = 0
    todayOutputTokens = 0
    todayRequests = 0
  }
}
