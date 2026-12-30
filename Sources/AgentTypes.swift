import Foundation
import SwiftUI

enum AgentSource: String, CaseIterable, Codable, Identifiable, Sendable {
  case codex
  case claudeCode
  case claudeDesktop
  case deepseek
  case opencode
  case gemini
  case omp
  case antigravity
  case workbuddy
  case workbuddyAi
  case zcode
  case kimi
  case grokBuild
  case pi
  case openclaw
  case hermes
  case droid
  case devin
  case qoder
  case qoderCli
  case codebuddyCode
  case openbitfun
  case commandCode
  case qianwenGo
  case minimaxCode

  var id: String { rawValue }

  var displayName: String {
    switch self {
    case .codex: return "Codex"
    case .claudeCode: return "Claude Code"
    case .claudeDesktop: return "Claude Desktop"
    case .deepseek: return "DSH"
    case .opencode: return "OpenCode"
    case .gemini: return "Gemini CLI"
    case .omp: return "omp"
    case .antigravity: return "Antigravity"
    case .workbuddy: return "WorkBuddy"
    case .workbuddyAi: return "WorkBuddy AI"
    case .zcode: return "ZCode"
    case .kimi: return "Kimi Code"
    case .grokBuild: return "Grok Build"
    case .pi: return "Pi"
    case .openclaw: return "OpenClaw"
    case .hermes: return "Hermes Agent"
    case .droid: return "Factory Droid"
    case .devin: return "Devin CLI"
    case .qoder: return "Qoder IDE"
    case .qoderCli: return "Qoder CLI"
    case .codebuddyCode: return "CodeBuddy Code"
    case .openbitfun: return "OpenBitFun"
    case .commandCode: return "Command Code"
    case .qianwenGo: return "千问 Go!"
    case .minimaxCode: return "MiniMax Code"
    }
  }

  var shortBadge: String {
    switch self {
    case .codex: return "CX"
    case .claudeCode: return "CC"
    case .claudeDesktop: return "CD"
    case .deepseek: return "DSH"
    case .opencode: return "OC"
    case .gemini: return "GM"
    case .omp: return "OMP"
    case .antigravity: return "AGY"
    case .workbuddy: return "WB"
    case .workbuddyAi: return "WBA"
    case .zcode: return "ZC"
    case .kimi: return "KM"
    case .grokBuild: return "GK"
    case .pi: return "PI"
    case .openclaw: return "CLW"
    case .hermes: return "HM"
    case .droid: return "DRD"
    case .devin: return "DV"
    case .qoder: return "QD"
    case .qoderCli: return "QDC"
    case .codebuddyCode: return "CBC"
    case .openbitfun: return "OBF"
    case .commandCode: return "CMD"
    case .qianwenGo: return "QW"
    case .minimaxCode: return "MM"
    }
  }

  var accentHex: String {
    switch self {
    case .codex: return "#10A37F"
    case .claudeCode: return "#D97757"
    case .claudeDesktop: return "#C2613F"
    case .deepseek: return "#4D6BFE"
    case .opencode: return "#6E7B8B"
    case .gemini: return "#4285F4"
    case .omp: return "#8B5CF6"
    case .antigravity: return "#06B6D4"
    case .workbuddy: return "#00B578"
    case .workbuddyAi: return "#0EA5E9"
    case .zcode: return "#2563EB"
    case .kimi: return "#6366F1"
    case .grokBuild: return "#E5E7EB"
    case .pi: return "#F59E0B"
    case .openclaw: return "#EF4444"
    case .hermes: return "#A855F7"
    case .droid: return "#F97316"
    case .devin: return "#14B8A6"
    case .qoder: return "#3B82F6"
    case .qoderCli: return "#60A5FA"
    case .codebuddyCode: return "#22C55E"
    case .openbitfun: return "#EC4899"
    case .commandCode: return "#84CC16"
    case .qianwenGo: return "#7C3AED"
    case .minimaxCode: return "#E11D48"
    }
  }

  var accentColor: Color {
    Color(hex: accentHex)
  }

  var defaultVendor: String {
    switch self {
    case .codex: return "openai"
    case .claudeCode, .claudeDesktop: return "anthropic"
    case .deepseek: return "deepseek"
    case .gemini, .antigravity: return "google"
    case .kimi: return "moonshot"
    case .grokBuild: return "xai"
    case .qianwenGo, .qoder, .qoderCli: return "qwen"
    case .minimaxCode: return "minimax"
    case .zcode: return "zhipu"
    case .workbuddy, .workbuddyAi, .codebuddyCode: return "hunyuan"
    case .opencode, .omp, .pi, .openclaw, .hermes, .droid, .devin, .openbitfun, .commandCode: return "openai"
    }
  }

  var isSQLitePrimary: Bool {
    switch self {
    case .opencode, .antigravity, .zcode, .openclaw, .devin, .qoder, .minimaxCode:
      return true
    default:
      return false
    }
  }

  var supportsFirstContentLatency: Bool {
    switch self {
    case .codex, .claudeCode, .claudeDesktop, .devin, .workbuddy, .workbuddyAi,
         .codebuddyCode, .openbitfun, .qianwenGo, .minimaxCode:
      return true
    default:
      return false
    }
  }

  var supportsReasoningSplit: Bool {
    switch self {
    case .deepseek, .commandCode, .minimaxCode:
      return false
    default:
      return true
    }
  }

  var defaultRootPaths: [String] {
    let env = ProcessInfo.processInfo.environment
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    func join(_ base: String, _ suffix: String) -> String {
      URL(fileURLWithPath: base).appendingPathComponent(suffix).path
    }
    func envDir(_ key: String) -> String? {
      guard let raw = env[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
      return (raw as NSString).expandingTildeInPath
    }
    let xdgData = envDir("XDG_DATA_HOME") ?? join(home, ".local/share")
    let appSupport = join(home, "Library/Application Support")
    switch self {
    case .codex:
      let base = envDir("CODEX_HOME") ?? join(home, ".codex")
      return [join(base, "sessions"), join(base, "archived_sessions")]
    case .claudeCode:
      let base = envDir("CLAUDE_CONFIG_DIR") ?? join(home, ".claude")
      return [join(base, "projects")]
    case .claudeDesktop:
      let base = envDir("CLAUDE_CONFIG_DIR") ?? join(home, ".claude")
      return [join(base, "projects")]
    case .deepseek:
      let base = envDir("DSH_HOME") ?? join(home, ".dsh")
      return [join(base, "sessions")]
    case .opencode:
      return [join(xdgData, "opencode/opencode.db")]
    case .gemini:
      if let gHome = envDir("GEMINI_CLI_HOME") {
        return [join(gHome, ".gemini/tmp")]
      }
      return [join(home, ".gemini/tmp")]
    case .omp:
      var roots: [String] = []
      if let custom = envDir("PI_CODING_AGENT_DIR") {
        roots.append(join(custom, "sessions"))
      } else {
        roots.append(join(home, ".omp/agent/sessions"))
      }
      roots.append(contentsOf: Self.profileSubpaths(parent: join(home, ".omp/profiles"), suffix: "sessions"))
      return roots
    case .antigravity:
      var roots = [
        join(home, ".gemini/antigravity-cli/conversations"),
        join(home, ".gemini/antigravity/conversations"),
        join(home, ".gemini/antigravity-ide/conversations"),
      ]
      let t3Base = envDir("T3CODE_HOME") ?? join(home, ".t3")
      let t3Providers = join(t3Base, "userdata/providers/antigravity")
      if let entries = try? FileManager.default.contentsOfDirectory(atPath: t3Providers) {
        for entry in entries.sorted() {
          roots.append(join(t3Providers, "\(entry)/antigravity-acp"))
        }
      }
      roots.append(join(appSupport, "orca/agy-sessions"))
      return roots
    case .workbuddy:
      return [join(home, ".workbuddy/projects")]
    case .workbuddyAi:
      return [join(home, ".workbuddy-ai/projects")]
    case .zcode:
      let base = envDir("ZCODE_DATA_BASE_DIR") ?? home
      return [join(base, ".zcode/cli/db/db.sqlite")]
    case .kimi:
      let base = envDir("KIMI_CODE_HOME") ?? join(home, ".kimi-code")
      return [join(base, "sessions")]
    case .grokBuild:
      let base = envDir("GROK_HOME") ?? join(home, ".grok")
      return [join(base, "sessions")]
    case .pi:
      let base = envDir("PI_CODING_AGENT_DIR") ?? join(home, ".pi/agent")
      return [join(base, "sessions")]
    case .openclaw:
      var roots: [String] = []
      let base = envDir("OPENCLAW_STATE_DIR") ?? join(home, ".openclaw")
      roots.append(contentsOf: Self.openClawDBPaths(stateDir: base))
      if let names = try? FileManager.default.contentsOfDirectory(atPath: home) {
        for name in names.sorted() where name.hasPrefix(".openclaw-") {
          roots.append(contentsOf: Self.openClawDBPaths(stateDir: join(home, name)))
        }
      }
      return roots
    case .hermes:
      var roots: [String] = []
      let base = envDir("HERMES_HOME") ?? join(home, ".hermes")
      roots.append(join(base, "logs"))
      if let names = try? FileManager.default.contentsOfDirectory(atPath: base) {
        for name in names.sorted() {
          let candidate = join(base, "\(name)/logs")
          if FileManager.default.fileExists(atPath: candidate) {
            roots.append(candidate)
          }
        }
      }
      return roots
    case .droid:
      return [join(home, ".factory/sessions")]
    case .devin:
      if let custom = envDir("CHISEL_SESSION_DB") {
        return [custom]
      }
      return [join(xdgData, "devin/cli/sessions.db")]
    case .qoder:
      return [
        join(appSupport, "Qoder/SharedClientCache/cache/db/local.db"),
        join(appSupport, "QoderCN/SharedClientCache/cache/db/local.db"),
      ]
    case .qoderCli:
      let intl = envDir("QODER_CONFIG_DIR") ?? join(home, ".qoder")
      let cn = envDir("QODERCN_CONFIG_DIR") ?? join(home, ".qoder-cn")
      return [join(intl, "projects"), join(cn, "projects")]
    case .codebuddyCode:
      let base = envDir("CODEBUDDY_CONFIG_DIR") ?? join(home, ".codebuddy")
      return [join(base, "projects")]
    case .openbitfun:
      let root = envDir("OPENBITFUN_USER_ROOT") ?? appSupport
      let obHome = envDir("OPENBITFUN_HOME") ?? join(home, ".openbitfun")
      return [join(root, "openbitfun/data/token_usage/records"), obHome]
    case .commandCode:
      return [join(home, ".commandcode/projects")]
    case .qianwenGo:
      return [join(appSupport, "Qianwen/qwen-agent")]
    case .minimaxCode:
      var roots: [String] = []
      let base = envDir("MINIMAX_DATA_DIR") ?? envDir("MAVIS_DATA_DIR") ?? join(home, ".minimax")
      roots.append(join(base, "v2/sqlite/runtime-state.sqlite"))
      if let names = try? FileManager.default.contentsOfDirectory(atPath: home) {
        let prefix = ".minimax-"
        for name in names.sorted() where name.hasPrefix(prefix) {
          let profile = String(name.dropFirst(prefix.count))
          if Self.isValidMinimaxProfile(profile) {
            roots.append(join(home, "\(name)/v2/sqlite/runtime-state.sqlite"))
          }
        }
      }
      return roots
    }
  }

  private static func isValidMinimaxProfile(_ profile: String) -> Bool {
    guard !profile.isEmpty, profile.count <= 64, !profile.contains(".."), !profile.hasSuffix(".") else {
      return false
    }
    guard let first = profile.unicodeScalars.first,
          CharacterSet.alphanumerics.contains(first) else { return false }
    let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
    return profile.unicodeScalars.allSatisfy { allowed.contains($0) }
  }

  private static func profileSubpaths(parent: String, suffix: String) -> [String] {
    guard let entries = try? FileManager.default.contentsOfDirectory(atPath: parent) else { return [] }
    return entries.sorted().map { URL(fileURLWithPath: parent).appendingPathComponent($0).appendingPathComponent(suffix).path }
  }

  private static func openClawDBPaths(stateDir: String) -> [String] {
    let agentsDir = URL(fileURLWithPath: stateDir).appendingPathComponent("agents").path
    guard let entries = try? FileManager.default.contentsOfDirectory(atPath: agentsDir) else { return [] }
    return entries.sorted().map {
      URL(fileURLWithPath: agentsDir).appendingPathComponent($0).appendingPathComponent("agent/openclaw-agent.sqlite").path
    }
  }
}

enum ExecutionTier: String, Codable, Sendable {
  case standard, fast, ultrafast, flex, unknown
  var label: String {
    switch self {
    case .standard: return "Standard"
    case .fast: return "Fast"
    case .ultrafast: return "Ultrafast"
    case .flex: return "Flex"
    case .unknown: return "未知"
    }
  }
  var shortLabel: String {
    switch self {
    case .standard: return "STD"
    case .fast: return "FAST"
    case .ultrafast: return "ULTRA"
    case .flex: return "FLEX"
    case .unknown: return ""
    }
  }
}

enum ReasoningEffort: String, Codable, Sendable {
  case minimal, low, medium, high, xhigh, max, unknown
  var label: String {
    switch self {
    case .minimal: return "Minimal"
    case .low: return "Low"
    case .medium: return "Medium"
    case .high: return "High"
    case .xhigh: return "XHigh"
    case .max: return "Max"
    case .unknown: return "未知"
    }
  }
}

struct ExecutionModeInfo: Codable, Equatable, Sendable {
  var tier: ExecutionTier = .unknown
  var effort: ReasoningEffort = .unknown
  var tierFromConfig: Bool = false
  var effortFromConfig: Bool = false

  var hasVisibleBadge: Bool {
    tier == .fast || tier == .ultrafast || tier == .flex || effort != .unknown
  }

  var badgeText: String {
    var parts: [String] = []
    if tier == .fast || tier == .ultrafast || tier == .flex {
      parts.append(tierFromConfig ? "\(tier.shortLabel)*" : tier.shortLabel)
    }
    if effort != .unknown {
      parts.append(effortFromConfig ? "\(effort.label)*" : effort.label)
    }
    return parts.joined(separator: " · ")
  }
}

struct NormalizedResponse: Identifiable, Sendable {
  let key: String
  let source: AgentSource
  let agentID: String
  let sessionTitle: String
  let project: String
  let model: String?
  let provider: String?
  let start: Date
  let firstContentAt: Date?
  let end: Date
  let inputTokens: Int
  let cachedInputTokens: Int
  let cacheWriteTokens: Int
  let outputTokens: Int
  let reasoningTokens: Int
  let executionTier: ExecutionTier
  let reasoningEffort: ReasoningEffort
  let isAdvisor: Bool

  var id: String { key }

  var durationSeconds: Double {
    max(0.5, min(900.0, end.timeIntervalSince(start)))
  }

  var totalTokens: Int {
    inputTokens + outputTokens
  }

  var firstContentLatencyMs: Double? {
    guard let first = firstContentAt, first >= start else { return nil }
    return first.timeIntervalSince(start) * 1000.0
  }
}

struct ToolAction: Sendable {
  let callID: String
  let name: String
  let callAt: Date
  var resultAt: Date?
  var failed: Bool?
}

enum AgentPhase: String, Codable, Sendable {
  case generating, tools, idle
}

struct AgentLiveSnapshot: Identifiable, Sendable {
  let id: String
  let source: AgentSource
  let title: String
  let project: String
  let model: String?
  let phase: AgentPhase
  let lastEventAt: Date
  let outputTPS: Double?
  let totalTPS: Double?
  let estimated: Bool
  let costPerSecUSD: Double
  let todayCostUSD: Double
  let perfScore: PerfScoreResult?
  let mode: ExecutionModeInfo
  let isSubAgent: Bool
  let isStandby: Bool
  let signalState: SignalState
}

struct SourceLiveSummary: Identifiable, Sendable {
  let source: AgentSource
  var id: String { source.rawValue }
  var detected: Bool
  var enabled: Bool
  var activeAgentCount: Int
  var outputTPS: Double
  var totalTPS: Double
  var estimatedShare: Double
  var costPerSecUSD: Double
  var todayCostUSD: Double
  var todayOutputTokens: Int
  var todayTotalTokens: Int
  var todayRequests: Int
  var history1m: [Double]
  var quotas: [QuotaWindowReading]
}

struct SpeedHistoryPoint: Identifiable, Sendable {
  let id: Int
  let timestamp: Date
  let outputTPS: Double
  let totalTPS: Double
  let costPerSecUSD: Double
}

enum PerfComponentID: String, CaseIterable, Codable, Identifiable, Sendable {
  case T, L, N, R, H, U, S
  var id: String { rawValue }
  var title: String {
    switch self {
    case .T: return "输出吞吐"
    case .L: return "首段延迟"
    case .N: return "工具节奏"
    case .R: return "思考速度"
    case .H: return "缓存命中"
    case .U: return "工具耗时"
    case .S: return "工具成功"
    }
  }
  var weight: Double {
    switch self {
    case .T: return 0.30
    case .L: return 0.20
    case .N: return 0.15
    case .R: return 0.10
    case .H: return 0.10
    case .U: return 0.10
    case .S: return 0.05
    }
  }
  var referenceText: String {
    switch self {
    case .T: return "50 tok/s"
    case .L: return "5.0 s"
    case .N: return "3 次/分"
    case .R: return "20 tok/s"
    case .H: return "95%"
    case .U: return "400 ms"
    case .S: return "95%"
    }
  }
}

enum PerfAbsentReason: String, Codable, Sendable {
  case notRecorded
  case fewSamples
  var label: String {
    switch self {
    case .notRecorded: return "未记录"
    case .fewSamples: return "样本不足"
    }
  }
}

struct PerfComponentReading: Identifiable, Sendable {
  let component: PerfComponentID
  var id: String { component.rawValue }
  let rawValue: Double?
  let subScore: Double?
  let samples: Int
  let absentReason: PerfAbsentReason?
  var formattedMeasure: String {
    guard let v = rawValue else { return absentReason?.label ?? "–" }
    switch component {
    case .T, .R: return "\(SpeedNumberFormatter.formatTPS(v)) tok/s"
    case .L: return v >= 1000 ? String(format: "%.2f s", v / 1000.0) : String(format: "%.0f ms", v)
    case .N: return String(format: "%.1f/分", v)
    case .H, .S: return String(format: "%.0f%%", v * 100.0)
    case .U: return v >= 1000 ? String(format: "%.2f s", v / 1000.0) : String(format: "%.0f ms", v)
    }
  }
}

struct PerfScoreResult: Sendable {
  let score: Double?
  let sampleCount: Int
  let components: [PerfComponentReading]
  let baselineDeltaPercent: Double?

  var formattedScore: String {
    guard let score else { return "–" }
    let rounded = Int((score).rounded())
    let f = NumberFormatter()
    f.numberStyle = .decimal
    return f.string(from: NSNumber(value: rounded)) ?? "\(rounded)"
  }
}

struct QuotaWindowReading: Identifiable, Sendable {
  let id: String
  let source: AgentSource
  let groupLabel: String
  let windowLabel: String
  let usedPercent: Double
  let spendUSD: Double
  let estimatedCapUSD: Double?
  let resetsAt: Date?
  let isEstimated: Bool
}

enum OrbStyleKind: String, CaseIterable, Codable, Identifiable, Sendable {
  case led, needle, liquid, reactor, minimal, character, streetball
  var id: String { rawValue }
  var title: String {
    switch self {
    case .led: return "LED 仪表"
    case .needle: return "指针转速表"
    case .liquid: return "能量液球"
    case .reactor: return "反应堆"
    case .minimal: return "极简圆环"
    case .character: return "伴侣角色"
    case .streetball: return "街球唱跳"
    }
  }

  var descriptionText: String {
    switch self {
    case .led: return "36 颗 LED 随速度依次点亮，经典仪表样式。"
    case .needle: return "赛车转速表：指针扫进红区，全速时顶住限位。"
    case .liquid: return "发光液体随速度上涨翻腾，到红线时沸腾。"
    case .reactor: return "反向旋转的能量环越转越快，红线时迸出电弧。"
    case .minimal: return "只有数字、细圆环和称号；最安静，缩小也清楚。"
    case .character: return "AI 娘站在桌面上随速度舞动，速度、性能、网速和费用浮在她身旁；角色跟着最快的模型更换。"
    case .streetball: return "原创街球达人边拍篮球边唱跳；速度越快，运球、舞步与音符律动越快。"
    }
  }
}

enum OrbMetricKind: String, CaseIterable, Codable, Identifiable, Sendable {
  case outputSpeed
  case totalThroughput
  case costPerSec
  var id: String { rawValue }
  var title: String {
    switch self {
    case .outputSpeed: return "输出速度"
    case .totalThroughput: return "总吞吐量"
    case .costPerSec: return "实时花费"
    }
  }
  var unitLabel: String {
    switch self {
    case .outputSpeed: return "tok/s"
    case .totalThroughput: return "tot/s"
    case .costPerSec: return "/s"
    }
  }
}

struct OrbConfig: Codable, Identifiable, Equatable, Sendable {
  static let minSize: Double = 96
  static let maxSize: Double = 320
  static let defaultSize: Double = 168
  static let sizePresets: [(title: String, value: Double)] = [
    ("小", 128),
    ("默认", 168),
    ("大", 216),
    ("超大", 264)
  ]

  var id: UUID = UUID()
  var name: String = "全部来源"
  var style: OrbStyleKind = .led
  var metric: OrbMetricKind = .outputSpeed
  /// Empty set means all enabled sources.
  var sources: Set<String> = []
  var size: Double = OrbConfig.defaultSize
  var showNameplate: Bool = true
  var showPerfChip: Bool = true
  var showTrafficChip: Bool = false
  var showCostChip: Bool = true
  var clickThrough: Bool = false
  var pinned: Bool = true
  var allSpaces: Bool = true
  var pinnedVendor: String? = nil
  var pinnedCharacterID: String? = nil
  var originX: Double? = nil
  var originY: Double? = nil

  var clampedSize: Double {
    guard size.isFinite else { return Self.defaultSize }
    return min(Self.maxSize, max(Self.minSize, size))
  }

  func includes(source: AgentSource) -> Bool {
    sources.isEmpty || sources.contains(source.rawValue)
  }
}

enum AppearanceMode: String, CaseIterable, Codable, Identifiable, Sendable {
  case auto, light, dark
  var id: String { rawValue }
  var title: String {
    switch self {
    case .auto: return "跟随系统"
    case .light: return "浅色"
    case .dark: return "深色"
    }
  }
  var colorScheme: ColorScheme? {
    switch self {
    case .auto: return nil
    case .light: return .light
    case .dark: return .dark
    }
  }
}

enum BlurStylePreset: String, CaseIterable, Codable, Identifiable, Sendable {
  case prismGlow

  var id: String { rawValue }

  var title: String { "棱镜流光" }

  var subtitle: String { "幻彩极光折射氛围" }
}

enum EffectsIntensity: String, CaseIterable, Codable, Identifiable, Sendable {
  case off, subtle, normal, full
  var id: String { rawValue }
  var title: String {
    switch self {
    case .off: return "关闭"
    case .subtle: return "柔和"
    case .normal: return "标准"
    case .full: return "热血全开"
    }
  }
  var multiplier: Double {
    switch self {
    case .off: return 0
    case .subtle: return 0.45
    case .normal: return 1.0
    case .full: return 1.75
    }
  }

  var descriptionText: String {
    switch self {
    case .off: return "关闭全部动效与粒子，最省电。"
    case .subtle: return "轻盈微动与柔和光晕，适合安静办公。"
    case .normal: return "均衡的速度反馈、波纹与主题动效。"
    case .full: return "强化光晕、音符/电弧与加速冲击感。"
    }
  }

  func effectiveMultiplier(reduceMotion: Bool) -> Double {
    guard reduceMotion else { return multiplier }
    return min(multiplier, EffectsIntensity.subtle.multiplier)
  }
}

extension Color {
  init(hex: String) {
    let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
    var int: UInt64 = 0
    Scanner(string: cleaned).scanHexInt64(&int)
    let r, g, b: Double
    if cleaned.count == 6 {
      r = Double((int >> 16) & 0xFF) / 255.0
      g = Double((int >> 8) & 0xFF) / 255.0
      b = Double(int & 0xFF) / 255.0
    } else {
      r = 0.39; g = 0.86; b = 0.95
    }
    self.init(red: r, green: g, blue: b)
  }
}

enum SpeedNumberFormatter {
  static func formatTPS(_ value: Double) -> String {
    guard value.isFinite, value >= 0.05 else { return "0" }
    if value >= 1_000_000 { return String(format: "%.0fM", value / 1_000_000.0) }
    if value >= 10_000 { return String(format: "%.0fk", value / 1_000.0) }
    if value >= 9.95 { return String(format: "%.0f", value) }
    return String(format: "%.1f", value)
  }

  static func formatTokens(_ count: Int) -> String {
    let absVal = abs(count)
    if absVal >= 100_000_000 { return String(format: "%.2f亿", Double(count) / 100_000_000.0) }
    if absVal >= 10_000 { return String(format: "%.1f万", Double(count) / 10_000.0) }
    if absVal >= 1_000 { return String(format: "%.1fk", Double(count) / 1_000.0) }
    return "\(count)"
  }

  static func formatBytesPerSec(_ bps: Double) -> String {
    guard bps.isFinite, bps >= 0 else { return "0 B/s" }
    if bps >= 1_000_000_000 { return String(format: "%.2f GB/s", bps / 1_000_000_000.0) }
    if bps >= 1_000_000 { return String(format: "%.1f MB/s", bps / 1_000_000.0) }
    if bps >= 1_000 { return String(format: "%.0f KB/s", bps / 1_000.0) }
    return String(format: "%.0f B/s", bps)
  }

  static func formatBytes(_ bytes: UInt64) -> String {
    let d = Double(bytes)
    if d >= 1_000_000_000 { return String(format: "%.2f GB", d / 1_000_000_000.0) }
    if d >= 1_000_000 { return String(format: "%.1f MB", d / 1_000_000.0) }
    if d >= 1_000 { return String(format: "%.0f KB", d / 1_000.0) }
    return "\(bytes) B"
  }
}
