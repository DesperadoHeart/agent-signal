import Foundation
import Network

/// Tracks rolling 5h & 7d local spend per source and model group (incl. Antigravity Gemini vs Claude/GPT separation, #125).
final class QuotaMonitor: @unchecked Sendable {
  struct SpendEntry: Sendable {
    let source: AgentSource
    let model: String?
    let timestamp: Date
    let costUSD: Double
  }

  enum ModelGroupFilter: String, Sendable {
    case all
    case antigravityGemini
    case antigravityClaudeGPT

    func matches(model: String?) -> Bool {
      switch self {
      case .all:
        return true
      case .antigravityGemini:
        let m = (model ?? "").lowercased()
        return m.contains("gemini") || m.contains("neon") || m.contains("carbon") || m.contains("hydrogen") || m.contains("helium")
      case .antigravityClaudeGPT:
        let m = (model ?? "").lowercased()
        return m.contains("claude") || m.contains("opus") || m.contains("sonnet") || m.contains("haiku") || m.contains("gpt") || m.contains("o3") || m.contains("o4")
      }
    }
  }

  private let lock = NSLock()
  private var ledger: [SpendEntry] = []

  func record(responses: [NormalizedResponse], pricing: PricingCatalog, now: Date = Date()) {
    guard !responses.isEmpty else { return }
    lock.lock(); defer { lock.unlock() }
    for r in responses {
      let cost = pricing.costUSD(for: r) ?? 0
      guard cost > 0 else { continue }
      ledger.append(SpendEntry(source: r.source, model: r.model, timestamp: r.end, costUSD: cost))
    }
    let cutoff = now.addingTimeInterval(-7 * 86400)
    ledger.removeAll { $0.timestamp < cutoff }
  }

  func spend(source: AgentSource, filter: ModelGroupFilter, windowSeconds: TimeInterval, now: Date) -> Double {
    lock.lock(); defer { lock.unlock() }
    let cutoff = now.addingTimeInterval(-windowSeconds)
    return ledger.reduce(0.0) { acc, entry in
      guard entry.source == source, entry.timestamp >= cutoff, entry.timestamp <= now,
            filter.matches(model: entry.model) else { return acc }
      return acc + entry.costUSD
    }
  }

  func readings(detectedSources: Set<AgentSource>, now: Date) -> [AgentSource: [QuotaWindowReading]] {
    var result: [AgentSource: [QuotaWindowReading]] = [:]

    func addWindow(source: AgentSource, groupLabel: String, filter: ModelGroupFilter, label: String, seconds: TimeInterval, estCap: Double) {
      let used = spend(source: source, filter: filter, windowSeconds: seconds, now: now)
      let pct = estCap > 0 ? min(100.0, (used / estCap) * 100.0) : 0
      let reading = QuotaWindowReading(
        id: "\(source.rawValue):\(groupLabel):\(label)",
        source: source,
        groupLabel: groupLabel,
        windowLabel: label,
        usedPercent: pct,
        spendUSD: used,
        estimatedCapUSD: estCap,
        resetsAt: now.addingTimeInterval(seconds),
        isEstimated: true
      )
      result[source, default: []].append(reading)
    }

    if detectedSources.contains(.codex) {
      addWindow(source: .codex, groupLabel: "Codex", filter: .all, label: "5h", seconds: 5 * 3600, estCap: 15.0)
      addWindow(source: .codex, groupLabel: "Codex", filter: .all, label: "7d", seconds: 7 * 86400, estCap: 120.0)
    }
    if detectedSources.contains(.claudeCode) {
      addWindow(source: .claudeCode, groupLabel: "Claude Code", filter: .all, label: "5h", seconds: 5 * 3600, estCap: 20.0)
      addWindow(source: .claudeCode, groupLabel: "Claude Code", filter: .all, label: "7d", seconds: 7 * 86400, estCap: 150.0)
    }
    if detectedSources.contains(.antigravity) {
      // Separated Gemini vs Claude/GPT quota windows per v1.13.2 #125
      addWindow(source: .antigravity, groupLabel: "Gemini", filter: .antigravityGemini, label: "5h", seconds: 5 * 3600, estCap: 18.0)
      addWindow(source: .antigravity, groupLabel: "Gemini", filter: .antigravityGemini, label: "7d", seconds: 7 * 86400, estCap: 120.0)
      addWindow(source: .antigravity, groupLabel: "Claude / GPT", filter: .antigravityClaudeGPT, label: "5h", seconds: 5 * 3600, estCap: 15.0)
      addWindow(source: .antigravity, groupLabel: "Claude / GPT", filter: .antigravityClaudeGPT, label: "7d", seconds: 7 * 86400, estCap: 100.0)
    }
    if detectedSources.contains(.qianwenGo) {
      addWindow(source: .qianwenGo, groupLabel: "千问 Go!", filter: .all, label: "5h", seconds: 5 * 3600, estCap: 10.0)
      addWindow(source: .qianwenGo, groupLabel: "千问 Go!", filter: .all, label: "7d", seconds: 7 * 86400, estCap: 60.0)
    }
    return result
  }
}

/// Optional LAN-only HTTP/JSON live speed server (numbers only, zero prompts/paths/models/costs).
final class LanFeedServer: @unchecked Sendable {
  struct FramePayload: Codable, Sendable {
    let version: Int
    let hostName: String
    let timestampMs: Int64
    let outputTPS: Double
    let estimatedShare: Double
    let activeAgents: Int
    let bySource: [String: Double]
    let history1m: [Double]
  }

  private let queue = DispatchQueue(label: "local.codexsignal.lan")
  private var listener: NWListener?
  private let lock = NSLock()
  private var latestPayload = Data("{}".utf8)
  private var accessKey: String = ""
  private(set) var isRunning = false
  private(set) var boundPort: UInt16 = 0

  func updatePayload(_ payload: FramePayload) {
    guard let data = try? JSONEncoder().encode(payload) else { return }
    lock.lock()
    latestPayload = data
    lock.unlock()
  }

  func configure(enabled: Bool, networkEnabled: Bool, port: UInt16, accessKey: String) {
    self.accessKey = accessKey.trimmingCharacters(in: .whitespacesAndNewlines)
    let shouldRun = enabled && networkEnabled
    if !shouldRun {
      stop()
      return
    }
    if isRunning && boundPort == port { return }
    stop()
    start(port: port)
  }

  private func start(port: UInt16) {
    guard let nwPort = NWEndpoint.Port(rawValue: port) else { return }
    do {
      let params = NWParameters.tcp
      let listener = try NWListener(using: params, on: nwPort)
      listener.service = NWListener.Service(name: Host.current().localizedName ?? "AgentSignal", type: "_agentsignal._tcp")
      listener.newConnectionHandler = { [weak self] conn in
        self?.handle(connection: conn)
      }
      listener.stateUpdateHandler = { [weak self] state in
        if case .ready = state {
          self?.isRunning = true
          self?.boundPort = listener.port?.rawValue ?? port
        } else if case .failed = state {
          self?.isRunning = false
        }
      }
      listener.start(queue: queue)
      self.listener = listener
    } catch {
      isRunning = false
    }
  }

  func stop() {
    listener?.cancel()
    listener = nil
    isRunning = false
    boundPort = 0
  }

  private func handle(connection: NWConnection) {
    guard Self.isLocalEndpoint(connection.endpoint) else {
      connection.cancel()
      return
    }
    connection.start(queue: queue)
    connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
      guard let self, let data, let req = String(data: data, encoding: .utf8) else {
        connection.cancel()
        return
      }
      let firstLine = req.split(separator: "\r\n", maxSplits: 1).first.map(String.init) ?? ""
      let parts = firstLine.split(separator: " ")
      guard parts.count >= 2, parts[0] == "GET" else {
        self.sendResponse(connection: connection, status: "405 Method Not Allowed", body: Data("{\"error\":\"method_not_allowed\"}".utf8))
        return
      }
      if !self.accessKey.isEmpty {
        let headerOK = req.lowercased().contains("x-access-key: \(self.accessKey.lowercased())")
          || req.contains("Bearer \(self.accessKey)")
          || parts[1].contains("key=\(self.accessKey)")
        if !headerOK {
          self.sendResponse(connection: connection, status: "401 Unauthorized", body: Data("{\"error\":\"unauthorized\"}".utf8))
          return
        }
      }
      self.lock.lock()
      let body = self.latestPayload
      self.lock.unlock()
      self.sendResponse(connection: connection, status: "200 OK", body: body)
    }
  }

  private func sendResponse(connection: NWConnection, status: String, body: Data) {
    let header = "HTTP/1.1 \(status)\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
    var response = Data(header.utf8)
    response.append(body)
    connection.send(content: response, completion: .contentProcessed { _ in
      connection.cancel()
    })
  }

  static func isLocalEndpoint(_ endpoint: NWEndpoint) -> Bool {
    guard case let .hostPort(host, _) = endpoint else { return false }
    switch host {
    case .ipv4(let addr):
      return isLocalIPv4(addr.debugDescription)
    case .ipv6(let addr):
      return isLocalIPv6(addr.debugDescription)
    case .name(let name, _):
      return name == "localhost" || name.hasSuffix(".local")
    @unknown default:
      return false
    }
  }

  static func isLocalIPv4(_ text: String) -> Bool {
    let cleaned = text.split(separator: "%").first.map(String.init) ?? text
    let parts = cleaned.split(separator: ".").compactMap { Int($0) }
    guard parts.count == 4 else { return false }
    let a = parts[0], b = parts[1]
    if a == 127 { return true }
    if a == 10 { return true }
    if a == 172 && (16...31).contains(b) { return true }
    if a == 192 && b == 168 { return true }
    if a == 169 && b == 254 { return true }
    return false
  }

  static func isLocalIPv6(_ text: String) -> Bool {
    let cleaned = (text.split(separator: "%").first.map(String.init) ?? text).lowercased()
    if cleaned == "::1" { return true }
    if cleaned.hasPrefix("::ffff:") {
      return isLocalIPv4(String(cleaned.dropFirst("::ffff:".count)))
    }
    if cleaned.hasPrefix("fe80:") || cleaned.hasPrefix("fc") || cleaned.hasPrefix("fd") {
      return true
    }
    return false
  }
}
