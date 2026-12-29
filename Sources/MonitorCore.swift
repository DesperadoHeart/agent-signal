import Foundation

enum SignalState: String, Codable, CaseIterable {
  case running, attention, completed, interrupted, unknown, offline
  var title: String {
    switch self {
    case .running: return "正在执行"
    case .attention: return "需要你处理"
    case .completed: return "本轮已完成"
    case .interrupted: return "任务已中断"
    case .unknown: return "状态待确认"
    case .offline: return "未连接"
    }
  }
  var detail: String {
    switch self {
    case .running: return "检测到明确的任务开始事件"
    case .attention: return "Agent 正在等待你的回答或确认"
    case .completed: return "本轮结束 · 不代表代码已验证通过"
    case .interrupted: return "本轮未正常完成，请检查会话"
    case .unknown: return "暂未找到可识别的任务状态事件"
    case .offline: return "等待任意 Agent 启动"
    }
  }
  var priority: Int {
    switch self {
    case .attention, .interrupted: return 0
    case .running: return 1
    case .unknown: return 2
    case .completed: return 3
    case .offline: return 4
    }
  }
}

struct ThreadRecord: Identifiable {
  let id: String
  let title: String
  let path: String
  let project: String
}

struct SignalSnapshot: Identifiable {
  let thread: ThreadRecord
  var state: SignalState
  var changedAt: Date?
  var lastEventAt: Date?
  var note: String?
  var outputTokensPerSecond: Double? = nil
  var speedNote: String? = nil
  var speedEstimated = false
  var id: String { thread.id }
}

// 与灯组显示口径一致：仅汇总执行中且有有效输出速度样本的会话。
func totalOutputTokensPerSecond(_ snapshots: [SignalSnapshot]) -> Double? {
  let running = snapshots.filter { $0.state == .running }
  if running.isEmpty { return 0 }
  let rates = running.compactMap(\.outputTokensPerSecond).filter { $0.isFinite && $0 >= 0 }
  return rates.isEmpty ? nil : rates.reduce(0, +)
}

// 窗口和菜单栏复用同一显示口径；保留内部精度，只在呈现时按统一规则格式化。
func totalOutputSpeedText(_ snapshots: [SignalSnapshot], includeLabel: Bool = true) -> String {
  let prefix = includeLabel ? "Total " : ""
  guard let rate = totalOutputTokensPerSecond(snapshots) else { return "\(prefix)0 tok/s" }
  let incomplete = snapshots.contains { $0.state == .running && $0.outputTokensPerSecond == nil }
  let formatted: String
  if !rate.isFinite || rate < 0.05 {
    formatted = "0"
  } else if rate >= 1_000_000 {
    formatted = String(format: "%.0fM", rate / 1_000_000.0)
  } else if rate >= 10_000 {
    formatted = String(format: "%.0fk", rate / 1_000.0)
  } else if rate >= 9.95 {
    formatted = String(format: "%.0f", rate)
  } else {
    formatted = String(format: "%.1f", rate)
  }
  return prefix + formatted + (incomplete ? " tok/s*" : " tok/s")
}

enum ISO8601DateParser {
  static func parse(_ text: String?) -> Date? {
    guard let text else { return nil }
    // FormatStyle avoids ICU formatter overhead on every log line during startup replay.
    return (try? fractionalStyle.parse(text)) ?? (try? standardStyle.parse(text))
      ?? fractional.date(from: text) ?? standard.date(from: text)
  }
  private static let fractionalStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
  private static let standardStyle = Date.ISO8601FormatStyle()
  private static let fractional: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
  }()
  private static let standard = ISO8601DateFormatter()
}

// 灯色转换与轮询解耦：首次连接、同色更新及预览均不触发提示音。
struct SoundTransitionGate {
  private var previousLamp: Int?
  mutating func shouldPlay(_ state: SignalState, preview: Bool = false) -> Bool {
    let lamp: Int?
    switch state {
    case .attention, .interrupted: lamp = 0
    case .running: lamp = 1
    case .completed: lamp = 2
    case .unknown, .offline: lamp = nil
    }
    if preview { previousLamp = nil; return false }
    let previous = previousLamp
    previousLamp = lamp
    guard let previous, let lamp else { return false }
    return previous != lamp
  }
}

struct SessionSoundGate {
  private var gates: [String: SoundTransitionGate] = [:]
  private var initialized = false
  mutating func shouldPlay(_ snapshots: [SignalSnapshot], connected: Bool, preview: Bool) -> Bool {
    guard connected, !preview else {
      gates = [:]
      initialized = false
      return false
    }
    guard !snapshots.isEmpty else { return false }
    let ids = Set(snapshots.map(\.id))
    gates = gates.filter { ids.contains($0.key) }
    var changed = false
    for snapshot in snapshots {
      let newSession = gates[snapshot.id] == nil
      var gate = gates[snapshot.id] ?? SoundTransitionGate()
      let transition = gate.shouldPlay(snapshot.state)
      // 新会话启动也提醒，但首次加载历史时不播放。
      let newActive = initialized && newSession && (snapshot.state == .running || snapshot.state == .attention)
      changed = changed || transition || newActive
      gates[snapshot.id] = gate
    }
    initialized = true
    return changed
  }
}
