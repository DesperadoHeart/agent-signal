import Foundation
import SQLite3

struct ParsedAgentState: Sendable {
  let agentID: String
  let source: AgentSource
  var title: String
  var project: String
  var model: String?
  var provider: String?
  var phase: AgentPhase
  var lastEventAt: Date
  var generatingStartedAt: Date?
  var mode: ExecutionModeInfo
  var isSubAgent: Bool
  var responses: [NormalizedResponse]
  var actions: [ToolAction]
}

struct MultiSourceScanBatch: Sendable {
  let detectedSources: Set<AgentSource>
  let agents: [String: ParsedAgentState]
  let newResponses: [NormalizedResponse]
}

enum SQLiteReadOnlyHelper {
  static func openReadOnly(path: String) -> OpaquePointer? {
    var isDir: ObjCBool = false
    let fm = FileManager.default
    guard fm.fileExists(atPath: path, isDirectory: &isDir), !isDir.boolValue else { return nil }
    // Never follow symlinks to SQLite databases.
    if let attrs = try? fm.attributesOfItem(atPath: path),
       (attrs[.type] as? FileAttributeType) == .typeSymbolicLink {
      return nil
    }
    var db: OpaquePointer?
    // Use SQLITE_OPEN_READONLY without URI immutable so WAL rows are visible when -wal exists,
    // and check if the directory is writable only if SQLite allows read-only access.
    let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
    guard sqlite3_open_v2(path, &db, flags, nil) == SQLITE_OK else {
      if let db { sqlite3_close(db) }
      return nil
    }
    sqlite3_busy_timeout(db, 250)
    return db
  }

  static func tableColumns(db: OpaquePointer, table: String) -> Set<String> {
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, "PRAGMA table_info(\(table))", -1, &stmt, nil) == SQLITE_OK else { return [] }
    defer { sqlite3_finalize(stmt) }
    var cols = Set<String>()
    while sqlite3_step(stmt) == SQLITE_ROW {
      if let ptr = sqlite3_column_text(stmt, 1) {
        cols.insert(String(cString: ptr))
      }
    }
    return cols
  }

  static func string(_ stmt: OpaquePointer?, _ col: Int32) -> String {
    guard let stmt, let ptr = sqlite3_column_text(stmt, col) else { return "" }
    return String(cString: ptr)
  }

  static func int64(_ stmt: OpaquePointer?, _ col: Int32) -> Int64 {
    guard let stmt else { return 0 }
    return sqlite3_column_int64(stmt, col)
  }

  static func double(_ stmt: OpaquePointer?, _ col: Int32) -> Double {
    guard let stmt else { return 0 }
    return sqlite3_column_double(stmt, col)
  }
}

enum ConfigModeReader {
  static func readModes(for source: AgentSource) -> ExecutionModeInfo {
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    var info = ExecutionModeInfo()
    switch source {
    case .codex:
      let path = URL(fileURLWithPath: ProcessInfo.processInfo.environment["CODEX_HOME"] ?? "\(home)/.codex")
        .appendingPathComponent("config.toml").path
      if let text = try? String(contentsOfFile: path, encoding: .utf8) {
        for line in text.split(separator: "\n") {
          let trimmed = line.trimmingCharacters(in: .whitespaces)
          if trimmed.hasPrefix("service_tier") && trimmed.contains("=") {
            let val = trimmed.split(separator: "=", maxSplits: 1).last.map { String($0) } ?? ""
            let cleaned = val.trimmingCharacters(in: CharacterSet(charactersIn: " \"'")).lowercased()
            info.tier = parseTier(cleaned, provider: "openai")
            info.tierFromConfig = info.tier != .unknown
          }
        }
      }
    case .antigravity:
      let path = "\(home)/.gemini/config/config.json"
      if let dict = readJSON(path) {
        if let tier = dict["vertexServiceTier"] as? String {
          info.tier = parseTier(tier, provider: "google")
          info.tierFromConfig = info.tier != .unknown
        }
      }
    case .workbuddy, .workbuddyAi:
      let folder = source == .workbuddy ? ".workbuddy" : ".workbuddy-ai"
      let path = "\(home)/\(folder)/settings.json"
      if let dict = readJSON(path), let effort = dict["reasoningEffort"] as? String {
        info.effort = parseEffort(effort)
        info.effortFromConfig = info.effort != .unknown
      }
    case .hermes:
      let path = "\(home)/.hermes/config.yaml"
      if let text = try? String(contentsOfFile: path, encoding: .utf8) {
        for line in text.split(separator: "\n") {
          let trimmed = line.trimmingCharacters(in: .whitespaces)
          if trimmed.hasPrefix("reasoning_effort:") {
            let val = trimmed.replacingOccurrences(of: "reasoning_effort:", with: "")
              .trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
            info.effort = parseEffort(val)
            info.effortFromConfig = info.effort != .unknown
          } else if trimmed.hasPrefix("service_tier:") {
            let val = trimmed.replacingOccurrences(of: "service_tier:", with: "")
              .trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
            info.tier = parseTier(val, provider: nil)
            info.tierFromConfig = info.tier != .unknown
          }
        }
      }
    default:
      break
    }
    return info
  }

  static func parseTier(_ raw: String?, provider: String? = nil) -> ExecutionTier {
    guard let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !s.isEmpty else {
      return .unknown
    }
    switch s {
    case "ultrafast", "ultraspeed": return .ultrafast
    case "fast", "priority": return .fast
    case "flex": return .flex
    case "standard", "default": return .standard
    case "unspecified": return .unknown
    default:
      if s.contains("ultrafast") || s.contains("ultraspeed") { return .ultrafast }
      if s.contains("fast") || s.contains("priority") { return .fast }
      return .unknown
    }
  }

  static func parseEffort(_ raw: String?) -> ReasoningEffort {
    guard let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !s.isEmpty else {
      return .unknown
    }
    switch s {
    case "minimal", "min": return .minimal
    case "low": return .low
    case "medium", "med": return .medium
    case "high": return .high
    case "xhigh", "extra_high": return .xhigh
    case "max": return .max
    default: return .unknown
    }
  }

  private static func readJSON(_ path: String) -> [String: Any]? {
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
          data.count <= 256 * 1024,
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
    return obj
  }
}

final class JSONLSessionCursor {
  let source: AgentSource
  let path: String
  var offset: UInt64 = 0
  var fileIdentity: UInt64 = 0
  var remainder = Data()
  var discardingInitialLine = false
  var isSeeded = false

  var title: String
  var project: String
  var model: String?
  var provider: String?
  var phase: AgentPhase = .idle
  var lastEventAt: Date = .distantPast
  var requestStartedAt: Date?
  var firstContentAt: Date?
  var streaming = false
  var mode = ExecutionModeInfo()
  var isSubAgent = false

  var seenKeys = Set<String>()
  var responses: [NormalizedResponse] = []
  var actions: [ToolAction] = []
  private var openActions: [String: Int] = [:]
  private var codexModern = false
  private var codexPrevOutput: Int?
  private var codexPrevTotal: Int?
  private var pendingNew: [NormalizedResponse] = []

  init(source: AgentSource, path: String) {
    self.source = source
    self.path = path
    let url = URL(fileURLWithPath: path)
    let parent = url.deletingLastPathComponent().lastPathComponent
    self.project = parent.isEmpty ? source.displayName : parent
    self.title = url.deletingPathExtension().lastPathComponent
    self.isSubAgent = path.contains("subagent") || path.contains("/agents/") || title.hasPrefix("agent-")
  }

  func drainNewResponses() -> [NormalizedResponse] {
    let out = pendingNew
    pendingNew.removeAll(keepingCapacity: false)
    return out
  }

  func readIncremental(now: Date) {
    guard let attrs = try? FileManager.default.attributesOfItem(atPath: path) else { return }
    let size = (attrs[.size] as? NSNumber)?.uint64Value ?? 0
    let identity = (attrs[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
    let mtime = (attrs[.modificationDate] as? Date) ?? .distantPast
    if mtime > lastEventAt && lastEventAt == .distantPast {
      lastEventAt = mtime
    }
    if size < offset || identity != fileIdentity {
      offset = 0
      remainder.removeAll(keepingCapacity: false)
      discardingInitialLine = false
      seenKeys.removeAll()
      responses.removeAll()
      actions.removeAll()
      openActions.removeAll()
      codexModern = false
      codexPrevOutput = nil
      codexPrevTotal = nil
      streaming = false
      requestStartedAt = nil
      firstContentAt = nil
    }
    fileIdentity = identity
    if offset == size {
      pruneOld(now: now)
      return
    }
    guard let handle = try? FileHandle(forReadingFrom: URL(fileURLWithPath: path)) else { return }
    defer { try? handle.close() }
    let tailLimit: UInt64 = 2 * 1024 * 1024
    if offset == 0 && size > tailLimit {
      offset = size - tailLimit
      discardingInitialLine = true
    }
    try? handle.seek(toOffset: offset)
    while offset < size {
      let toRead = Int(min(tailLimit, size - offset))
      guard let chunk = try? handle.read(upToCount: toRead), !chunk.isEmpty else { break }
      offset += UInt64(chunk.count)
      remainder.append(chunk)
      var consumed = remainder.startIndex
      while let nl = remainder[consumed...].firstIndex(of: 10) {
        let line = remainder[consumed..<nl]
        consumed = remainder.index(after: nl)
        if discardingInitialLine { discardingInitialLine = false; continue }
        guard line.count <= 4 * 1024 * 1024,
              let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
        consume(obj, fallbackDate: mtime)
      }
      remainder.removeSubrange(..<consumed)
    }
    isSeeded = true
    pruneOld(now: now)
  }

  private func pruneOld(now: Date) {
    let cutoff = now.addingTimeInterval(-1800)
    responses.removeAll { $0.end < cutoff }
    if actions.count > 64 {
      actions.removeFirst(actions.count - 64)
      openActions.removeAll()
    }
  }

  private func consume(_ obj: [String: Any], fallbackDate: Date) {
    switch source {
    case .codex:
      consumeCodex(obj, fallbackDate: fallbackDate)
    case .claudeCode, .claudeDesktop:
      consumeClaude(obj, fallbackDate: fallbackDate)
    default:
      consumeGenericJSONL(obj, fallbackDate: fallbackDate)
    }
  }

  private func parseDate(_ value: Any?, fallback: Date) -> Date {
    if let s = value as? String, let d = ISO8601DateParser.parse(s) { return d }
    if let n = (value as? NSNumber)?.doubleValue, n.isFinite, n > 0 {
      return n > 10_000_000_000 ? Date(timeIntervalSince1970: n / 1000.0) : Date(timeIntervalSince1970: n)
    }
    return fallback
  }

  private func recordResponse(
    key: String,
    start: Date,
    first: Date?,
    end: Date,
    input: Int,
    cached: Int,
    cacheWrite: Int,
    output: Int,
    reasoning: Int,
    model: String?,
    provider: String?,
    tier: ExecutionTier,
    effort: ReasoningEffort,
    isAdvisor: Bool = false
  ) {
    guard output >= 0, input >= 0, output > 0 || input > 0 else { return }
    guard end >= start.addingTimeInterval(-1), end.timeIntervalSince(start) <= 900 else { return }
    guard seenKeys.insert(key).inserted else { return }
    let clampedStart = min(start, end.addingTimeInterval(-0.5))
    let resp = NormalizedResponse(
      key: key,
      source: source,
      agentID: path,
      sessionTitle: title,
      project: project,
      model: model ?? self.model,
      provider: provider ?? self.provider,
      start: clampedStart,
      firstContentAt: first,
      end: end,
      inputTokens: input,
      cachedInputTokens: min(max(0, cached), max(0, input)),
      cacheWriteTokens: min(max(0, cacheWrite), max(0, input - min(max(0, cached), max(0, input)))),
      outputTokens: output,
      reasoningTokens: min(max(0, reasoning), max(0, output)),
      executionTier: tier,
      reasoningEffort: effort,
      isAdvisor: isAdvisor
    )
    responses.append(resp)
    pendingNew.append(resp)
  }

  private func consumeCodex(_ obj: [String: Any], fallbackDate: Date) {
    let date = parseDate(obj["timestamp"], fallback: fallbackDate)
    if date > lastEventAt { lastEventAt = date }
    let kind = obj["type"] as? String ?? ""
    let payload = obj["payload"] as? [String: Any] ?? [:]
    let type = payload["type"] as? String ?? ""

    if kind == "turn_context" {
      if let m = payload["model"] as? String, !m.isEmpty { model = m }
      if let cwd = payload["cwd"] as? String, !cwd.isEmpty {
        project = URL(fileURLWithPath: cwd).lastPathComponent
      }
      if let st = payload["service_tier"] as? String {
        let t = ConfigModeReader.parseTier(st, provider: "openai")
        if t != .unknown { mode.tier = t; mode.tierFromConfig = false }
      }
      if let eff = payload["reasoning_effort"] as? String ?? (payload["effort"] as? String) {
        let e = ConfigModeReader.parseEffort(eff)
        if e != .unknown { mode.effort = e; mode.effortFromConfig = false }
      }
      return
    }
    if kind == "session_meta" {
      if let cwd = payload["cwd"] as? String, !cwd.isEmpty {
        project = URL(fileURLWithPath: cwd).lastPathComponent
      }
      return
    }
    if kind == "event_msg" {
      switch type {
      case "task_started", "turn_started", "user_message":
        if !streaming { requestStartedAt = date; firstContentAt = nil; phase = .generating }
      case "task_complete", "task_completed", "turn_completed", "turn_aborted", "task_aborted", "task_failed":
        phase = .idle; requestStartedAt = nil; firstContentAt = nil; streaming = false
      case "token_count":
        if codexModern {
          if streaming { requestStartedAt = date; firstContentAt = nil; streaming = false; phase = .tools }
          return
        }
        guard let info = payload["info"] as? [String: Any],
              let total = info["total_token_usage"] as? [String: Any],
              let outTotal = total["output_tokens"] as? Int else { return }
        let totalAll = total["total_tokens"] as? Int ?? outTotal
        if codexPrevTotal == totalAll { return }
        let last = info["last_token_usage"] as? [String: Any]
        let deltaOut = codexPrevOutput.map { outTotal - $0 }.flatMap { $0 >= 0 ? $0 : nil } ?? (last?["output_tokens"] as? Int ?? outTotal)
        let inTok = last?["input_tokens"] as? Int ?? (total["input_tokens"] as? Int ?? 0)
        let cached = last?["cached_input_tokens"] as? Int ?? 0
        let reasoning = last?["reasoning_output_tokens"] as? Int ?? 0
        codexPrevOutput = outTotal
        codexPrevTotal = totalAll
        let start = requestStartedAt ?? date.addingTimeInterval(-1)
        recordResponse(
          key: "codex:\(path):\(Int(date.timeIntervalSince1970 * 1000)):\(totalAll)",
          start: start, first: firstContentAt, end: date,
          input: inTok, cached: cached, cacheWrite: 0, output: deltaOut, reasoning: reasoning,
          model: model, provider: "openai", tier: mode.tier, effort: mode.effort
        )
        requestStartedAt = date; firstContentAt = nil; streaming = false; phase = .tools
      default: break
      }
    } else if kind == "token_usage_record" {
      codexModern = true
      guard let usage = payload["usage"] as? [String: Any] else { return }
      let respId = payload["response_id"] as? String ?? "\(Int(date.timeIntervalSince1970 * 1000))"
      let inTok = usage["input_tokens"] as? Int ?? 0
      let cached = usage["cached_input_tokens"] as? Int ?? 0
      let outTok = usage["output_tokens"] as? Int ?? 0
      let reasoning = usage["reasoning_output_tokens"] as? Int ?? 0
      let start = requestStartedAt ?? date.addingTimeInterval(-1)
      recordResponse(
        key: "codex:resp:\(respId)",
        start: start, first: firstContentAt, end: date,
        input: inTok, cached: cached, cacheWrite: 0, output: outTok, reasoning: reasoning,
        model: payload["model"] as? String ?? model, provider: "openai", tier: mode.tier, effort: mode.effort
      )
      requestStartedAt = date; firstContentAt = nil; streaming = false; phase = .tools
    } else if kind == "response_item" {
      if type.hasSuffix("_call"), let callId = payload["call_id"] as? String ?? payload["id"] as? String {
        let name = payload["name"] as? String ?? "tool"
        openActions[callId] = actions.count
        actions.append(ToolAction(callID: callId, name: name, callAt: date, resultAt: nil, failed: nil))
        if !streaming { requestStartedAt = requestStartedAt ?? date }
        if firstContentAt == nil { firstContentAt = date }
        streaming = true; phase = .generating
      } else if type.hasSuffix("_output") {
        if let callId = payload["call_id"] as? String, let idx = openActions.removeValue(forKey: callId), idx < actions.count {
          actions[idx].resultAt = date
          actions[idx].failed = (payload["status"] as? String)?.lowercased() == "error"
        }
        if !streaming { requestStartedAt = date; firstContentAt = nil; phase = .generating }
      } else if type == "reasoning" || (type == "message" && payload["role"] as? String == "assistant") {
        if !streaming { requestStartedAt = requestStartedAt ?? date }
        if firstContentAt == nil { firstContentAt = date }
        streaming = true; phase = .generating
      } else if type == "message", payload["role"] as? String == "user" {
        if !streaming { requestStartedAt = date; firstContentAt = nil; phase = .generating }
      }
    }
  }

  private func consumeClaude(_ obj: [String: Any], fallbackDate: Date) {
    let date = parseDate(obj["timestamp"], fallback: fallbackDate)
    if date > lastEventAt { lastEventAt = date }
    if let cwd = obj["cwd"] as? String, !cwd.isEmpty {
      project = URL(fileURLWithPath: cwd).lastPathComponent
    }
    if let slug = obj["slug"] as? String, !slug.isEmpty {
      title = slug
    }
    let type = obj["type"] as? String ?? ""
    if type == "user" {
      if let msg = obj["message"] as? [String: Any], let blocks = msg["content"] as? [[String: Any]] {
        for b in blocks where b["type"] as? String == "tool_result" {
          if let tid = b["tool_use_id"] as? String, let idx = openActions.removeValue(forKey: tid), idx < actions.count {
            actions[idx].resultAt = date
            actions[idx].failed = b["is_error"] as? Bool ?? false
          }
        }
      }
      requestStartedAt = date
      firstContentAt = nil
      streaming = false
      phase = .generating
      return
    }
    if type == "assistant", let msg = obj["message"] as? [String: Any] {
      if let m = msg["model"] as? String, !m.isEmpty { model = m }
      if firstContentAt == nil { firstContentAt = date }
      if let blocks = msg["content"] as? [[String: Any]] {
        for b in blocks where b["type"] as? String == "tool_use" {
          if let tid = b["id"] as? String {
            openActions[tid] = actions.count
            actions.append(ToolAction(callID: tid, name: b["name"] as? String ?? "tool", callAt: date, resultAt: nil, failed: nil))
          }
        }
      }
      if let usage = msg["usage"] as? [String: Any] {
        let outTok = (usage["output_tokens"] as? NSNumber)?.intValue ?? 0
        let inRaw = (usage["input_tokens"] as? NSNumber)?.intValue ?? 0
        let cached = (usage["cache_read_input_tokens"] as? NSNumber)?.intValue ?? 0
        let cacheWrite = (usage["cache_creation_input_tokens"] as? NSNumber)?.intValue ?? 0
        let totalIn = inRaw + cached + cacheWrite
        let reasoning = (usage["reasoning_tokens"] as? NSNumber)?.intValue ?? 0
        let msgId = (msg["id"] as? String) ?? (obj["requestId"] as? String) ?? "\(Int(date.timeIntervalSince1970 * 1000))"
        let speedStr = usage["speed"] as? String
        let tier = ConfigModeReader.parseTier(speedStr, provider: "anthropic")
        if tier != .unknown { mode.tier = tier; mode.tierFromConfig = false }
        let start = requestStartedAt ?? date.addingTimeInterval(-1)
        recordResponse(
          key: "\(source.rawValue):\(msgId)",
          start: start, first: firstContentAt, end: date,
          input: totalIn, cached: cached, cacheWrite: cacheWrite,
          output: outTok, reasoning: reasoning,
          model: msg["model"] as? String ?? model,
          provider: "anthropic",
          tier: mode.tier, effort: mode.effort
        )
        let stopReason = msg["stop_reason"] as? String
        if stopReason == "tool_use" {
          phase = .tools
        } else if stopReason == "end_turn" || stopReason == "stop_sequence" {
          phase = .idle
        } else {
          phase = .tools
        }
        requestStartedAt = date
        firstContentAt = nil
        streaming = false
      } else {
        streaming = true
        phase = .generating
      }
    }
  }

  private func consumeGenericJSONL(_ obj: [String: Any], fallbackDate: Date) {
    let date = parseDate(obj["timestamp"] ?? obj["created_at"] ?? obj["ts"] ?? obj["time"], fallback: fallbackDate)
    if date > lastEventAt { lastEventAt = date }
    if let m = (obj["model"] as? String) ?? ((obj["message"] as? [String: Any])?["model"] as? String), !m.isEmpty {
      model = m
    }
    if let p = (obj["provider"] as? String) ?? ((obj["message"] as? [String: Any])?["provider"] as? String), !p.isEmpty {
      provider = p
    }
    if let cwd = obj["cwd"] as? String, !cwd.isEmpty {
      project = URL(fileURLWithPath: cwd).lastPathComponent
    }
    if let eff = (obj["effort"] as? String) ?? (obj["reasoningEffort"] as? String) {
      let parsed = ConfigModeReader.parseEffort(eff)
      if parsed != .unknown { mode.effort = parsed; mode.effortFromConfig = false }
    }
    let msg = obj["message"] as? [String: Any]
    let usage = (obj["usage"] as? [String: Any])
      ?? (msg?["usage"] as? [String: Any])
      ?? (obj["tokens"] as? [String: Any])
    if let usage {
      let inTok = (usage["input_tokens"] as? NSNumber)?.intValue
        ?? (usage["inputTokens"] as? NSNumber)?.intValue
        ?? (usage["prompt_tokens"] as? NSNumber)?.intValue ?? 0
      let cached = (usage["cached_input_tokens"] as? NSNumber)?.intValue
        ?? (usage["cacheReadTokens"] as? NSNumber)?.intValue
        ?? (usage["cache_read_input_tokens"] as? NSNumber)?.intValue
        ?? (usage["cached"] as? NSNumber)?.intValue ?? 0
      let cacheWrite = (usage["cache_creation_input_tokens"] as? NSNumber)?.intValue
        ?? (usage["cacheWriteTokens"] as? NSNumber)?.intValue ?? 0
      let outTok = (usage["output_tokens"] as? NSNumber)?.intValue
        ?? (usage["outputTokens"] as? NSNumber)?.intValue
        ?? (usage["completion_tokens"] as? NSNumber)?.intValue ?? 0
      let reasoning = (usage["reasoning_tokens"] as? NSNumber)?.intValue
        ?? (usage["reasoningTokens"] as? NSNumber)?.intValue
        ?? (usage["thoughtsTokenCount"] as? NSNumber)?.intValue ?? 0
      let durMs = (usage["duration_ms"] as? NSNumber)?.doubleValue
        ?? (obj["duration_ms"] as? NSNumber)?.doubleValue
        ?? (usage["api_duration_ms"] as? NSNumber)?.doubleValue
      let firstMs = (usage["first_content_ms"] as? NSNumber)?.doubleValue
        ?? (obj["first_content_ms"] as? NSNumber)?.doubleValue
      let start = durMs.map { date.addingTimeInterval(-max(0.5, min(900, $0 / 1000.0))) }
        ?? requestStartedAt ?? date.addingTimeInterval(-1)
      let first = firstMs.map { start.addingTimeInterval(max(0, $0 / 1000.0)) }
      let reqId = (obj["id"] as? String) ?? (obj["request_id"] as? String)
        ?? (msg?["id"] as? String) ?? "\(Int(date.timeIntervalSince1970 * 1000)):\(outTok)"
      let tier = PricingCatalog.tierHint(fromRawModel: model) ?? mode.tier
      recordResponse(
        key: "\(source.rawValue):\(reqId)",
        start: start, first: first, end: date,
        input: inTok, cached: cached, cacheWrite: cacheWrite,
        output: outTok, reasoning: reasoning,
        model: model, provider: provider,
        tier: tier, effort: mode.effort
      )
      requestStartedAt = date
      phase = .tools
    } else if let role = (obj["role"] as? String) ?? (msg?["role"] as? String), role == "user" {
      requestStartedAt = date
      phase = .generating
    }
  }
}

/// Independent clean-room MiniMax Code parser (METRICS 4.24, incl. v1.13.2 advisor calls).
enum MinimaxCodeParser {
  static func parseDatabase(path: String, seenKeys: inout Set<String>, now: Date) -> ([ParsedAgentState], [NormalizedResponse]) {
    guard let db = SQLiteReadOnlyHelper.openReadOnly(path: path) else { return ([], []) }
    defer { sqlite3_close(db) }
    let sessionCols = SQLiteReadOnlyHelper.tableColumns(db: db, table: "local_runtime_sessions")
    let msgCols = SQLiteReadOnlyHelper.tableColumns(db: db, table: "local_runtime_message_rows")
    guard sessionCols.contains("session_id"), sessionCols.contains("workspace_dir"),
          msgCols.contains("session_id"), msgCols.contains("msg_id"),
          msgCols.contains("role"), msgCols.contains("created_at_ms"), msgCols.contains("data_json") else {
      return ([], [])
    }

    var sessions: [String: (project: String, parent: String?, updatedMs: Int64)] = [:]
    var sStmt: OpaquePointer?
    if sqlite3_prepare_v2(db, "SELECT session_id, parent_session_id, workspace_dir, updated_at_ms FROM local_runtime_sessions", -1, &sStmt, nil) == SQLITE_OK {
      while sqlite3_step(sStmt) == SQLITE_ROW {
        let sid = SQLiteReadOnlyHelper.string(sStmt, 0)
        let parent = SQLiteReadOnlyHelper.string(sStmt, 1)
        let ws = SQLiteReadOnlyHelper.string(sStmt, 2)
        let updated = SQLiteReadOnlyHelper.int64(sStmt, 3)
        sessions[sid] = (URL(fileURLWithPath: ws).lastPathComponent, parent.isEmpty ? nil : parent, updated)
      }
      sqlite3_finalize(sStmt)
    }
    guard !sessions.isEmpty else { return ([], []) }

    var states: [String: ParsedAgentState] = [:]
    var newResps: [NormalizedResponse] = []
    let cutoffMs = Int64((now.addingTimeInterval(-86400 * 30).timeIntervalSince1970) * 1000)

    var mStmt: OpaquePointer?
    let query = """
    SELECT session_id, msg_id, role, created_at_ms, data_json
    FROM local_runtime_message_rows
    WHERE created_at_ms >= ?
    ORDER BY created_at_ms ASC
    """
    guard sqlite3_prepare_v2(db, query, -1, &mStmt, nil) == SQLITE_OK else { return ([], []) }
    defer { sqlite3_finalize(mStmt) }
    sqlite3_bind_int64(mStmt, 1, cutoffMs)

    while sqlite3_step(mStmt) == SQLITE_ROW {
      let sid = SQLiteReadOnlyHelper.string(mStmt, 0)
      guard let sess = sessions[sid] else { continue }
      let msgId = SQLiteReadOnlyHelper.string(mStmt, 1)
      let role = SQLiteReadOnlyHelper.string(mStmt, 2)
      let tsMs = SQLiteReadOnlyHelper.int64(mStmt, 3)
      let dataJSON = SQLiteReadOnlyHelper.string(mStmt, 4)
      guard tsMs > 0, dataJSON.utf8.count <= 32 * 1024 * 1024,
            let data = dataJSON.data(using: .utf8),
            let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
      let endDate = Date(timeIntervalSince1970: Double(tsMs) / 1000.0)
      let agentID = "minimaxCode:\(path)#\(sid)"
      var st = states[agentID] ?? ParsedAgentState(
        agentID: agentID,
        source: .minimaxCode,
        title: "MiniMax \(sid.prefix(8))",
        project: sess.project.isEmpty ? "MiniMax Code" : sess.project,
        model: "MiniMax-M4",
        provider: "minimax",
        phase: .idle,
        lastEventAt: endDate,
        generatingStartedAt: nil,
        mode: ExecutionModeInfo(),
        isSubAgent: sess.parent != nil,
        responses: [],
        actions: []
      )
      if endDate > st.lastEventAt { st.lastEventAt = endDate }
      let kind = obj["kind"] as? String

      // Main assistant step row
      if role == "assistant", kind == nil, let usage = obj["usage"] as? [String: Any] {
        let inRaw = (usage["input_tokens"] as? NSNumber)?.intValue ?? 0
        let cached = (usage["cache_read"] as? NSNumber)?.intValue ?? 0
        let cacheWrite = (usage["cache_write"] as? NSNumber)?.intValue ?? 0
        let outTok = (usage["output_tokens"] as? NSNumber)?.intValue ?? 0
        let reqDurMs = (usage["request_duration_ms"] as? NSNumber)?.doubleValue ?? 1000
        let decDurMs = (usage["decode_duration_ms"] as? NSNumber)?.doubleValue
        let durationSec = max(0.5, min(900.0, reqDurMs / 1000.0))
        let startDate = endDate.addingTimeInterval(-durationSec)
        let firstDate = decDurMs.map { endDate.addingTimeInterval(-max(0, min(durationSec, $0 / 1000.0))) }
        let modelId = (obj["model"] as? String) ?? st.model
        let key = "minimaxCode:\(msgId)"
        if (inRaw > 0 || outTok > 0), seenKeys.insert(key).inserted {
          let resp = NormalizedResponse(
            key: key, source: .minimaxCode, agentID: agentID,
            sessionTitle: st.title, project: st.project,
            model: modelId, provider: "minimax",
            start: startDate, firstContentAt: firstDate, end: endDate,
            inputTokens: inRaw + cached + cacheWrite,
            cachedInputTokens: cached, cacheWriteTokens: cacheWrite,
            outputTokens: outTok, reasoningTokens: 0,
            executionTier: .unknown, reasoningEffort: .unknown, isAdvisor: false
          )
          if endDate >= now.addingTimeInterval(-1800) { st.responses.append(resp) }
          newResps.append(resp)
        }
        st.phase = .tools
      } else if role == "user", kind == nil {
        st.phase = .generating
        st.generatingStartedAt = endDate
      }

      // v1.13.2 Advisor calls inside tool_calls (advisor / advisor_review)
      if let toolCalls = obj["tool_calls"] as? [[String: Any]] {
        for call in toolCalls {
          let toolName = call["tool_name"] as? String ?? ""
          guard toolName == "advisor" || toolName == "advisor_review",
                let toolCallId = call["tool_call_id"] as? String,
                let resultStr = call["tool_call_result_data"] as? String,
                resultStr.utf8.count <= 1024 * 1024,
                let resData = resultStr.data(using: .utf8),
                let resObj = try? JSONSerialization.jsonObject(with: resData) as? [String: Any],
                let details = resObj["details"] as? [String: Any] else { continue }
          let inputTok = (details["inputTokens"] as? NSNumber)?.intValue ?? 0
          let cacheRead = (details["cacheReadTokens"] as? NSNumber)?.intValue ?? 0
          let cacheWrite = (details["cacheWriteTokens"] as? NSNumber)?.intValue ?? 0
          let outputTok = (details["outputTokens"] as? NSNumber)?.intValue ?? 0
          guard inputTok > 0 || outputTok > 0 else { continue }
          let durMs = (details["durationMs"] as? NSNumber)?.doubleValue ?? 1000
          let durationSec = max(0.5, min(900.0, durMs / 1000.0))
          let startDate = endDate.addingTimeInterval(-durationSec)
          let advProvider = (details["providerId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
          let advModel = (details["modelId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
          let key = "minimaxCode:\(msgId)#\(toolCallId)"
          if seenKeys.insert(key).inserted {
            let cachedClamped = min(max(0, cacheRead), inputTok)
            let writeClamped = min(max(0, cacheWrite), max(0, inputTok - cachedClamped))
            let resp = NormalizedResponse(
              key: key, source: .minimaxCode, agentID: agentID,
              sessionTitle: st.title, project: st.project,
              model: (advModel?.isEmpty == false ? advModel : nil),
              provider: (advProvider?.isEmpty == false ? advProvider : nil),
              start: startDate, firstContentAt: nil, end: endDate,
              inputTokens: inputTok,
              cachedInputTokens: cachedClamped,
              cacheWriteTokens: writeClamped,
              outputTokens: outputTok, reasoningTokens: 0,
              executionTier: .unknown, reasoningEffort: .unknown, isAdvisor: true
            )
            if endDate >= now.addingTimeInterval(-1800) { st.responses.append(resp) }
            newResps.append(resp)
          }
        }
      }
      states[agentID] = st
    }
    return (Array(states.values), newResps)
  }
}

final class MultiSourceScanner: @unchecked Sendable {
  private let lock = NSLock()
  private var cursors: [String: JSONLSessionCursor] = [:]
  private var antigravityCursors: [String: AntigravityConversationCursor] = [:]
  private var sqliteMetaCache: [String: (dbMtime: Date, walMtime: Date, walSize: UInt64, states: [ParsedAgentState])] = [:]
  private var seenSQLiteKeys = Set<String>()
  private var lastDiscovery = Date.distantPast
  private var cachedFiles: [(AgentSource, String)] = []
  private var cachedDBs: [(AgentSource, String)] = []
  private var configModes: [AgentSource: ExecutionModeInfo] = [:]
  private var detectedSources = Set<AgentSource>()

  private func fileSignature(path: String) -> (dbMtime: Date, walMtime: Date, walSize: UInt64)? {
    let fm = FileManager.default
    guard let dbAttrs = try? fm.attributesOfItem(atPath: path) else { return nil }
    let dbMtime = (dbAttrs[.modificationDate] as? Date) ?? .distantPast
    let walAttrs = try? fm.attributesOfItem(atPath: path + "-wal")
    let walMtime = (walAttrs?[.modificationDate] as? Date) ?? .distantPast
    let walSize = (walAttrs?[.size] as? NSNumber)?.uint64Value ?? 0
    return (dbMtime, walMtime, walSize)
  }

  func scan(enabledSources: Set<AgentSource>, customFolders: [String: [String]], now: Date) -> MultiSourceScanBatch {
    lock.lock()
    defer { lock.unlock() }

    if now.timeIntervalSince(lastDiscovery) >= 25 || (cachedFiles.isEmpty && cachedDBs.isEmpty) {
      lastDiscovery = now
      autoreleasepool {
        discover(enabledSources: enabledSources, customFolders: customFolders)
      }
    }

    // Keep seenSQLiteKeys bounded for long-running sessions.
    if seenSQLiteKeys.count > 12_000 {
      seenSQLiteKeys.removeAll(keepingCapacity: false)
    }

    var agents: [String: ParsedAgentState] = [:]
    var allNewResponses: [NormalizedResponse] = []

    // 1. JSONL sources
    for (source, path) in cachedFiles where enabledSources.contains(source) {
      let key = "\(source.rawValue):\(path)"
      let cursor = cursors[key] ?? {
        let c = JSONLSessionCursor(source: source, path: path)
        if let cfg = configModes[source] { c.mode = cfg }
        cursors[key] = c
        return c
      }()
      cursor.readIncremental(now: now)
      let news = cursor.drainNewResponses()
      allNewResponses.append(contentsOf: news)

      // Determine signal state for traffic light bridge
      let state: SignalState
      if cursor.phase == .generating && now.timeIntervalSince(cursor.lastEventAt) <= 600 {
        state = .running
      } else if cursor.phase == .tools && now.timeIntervalSince(cursor.lastEventAt) <= 600 {
        state = .running
      } else if !cursor.responses.isEmpty {
        state = .completed
      } else {
        state = .unknown
      }
      _ = state
      agents[key] = ParsedAgentState(
        agentID: key,
        source: source,
        title: cursor.title,
        project: cursor.project,
        model: cursor.model,
        provider: cursor.provider,
        phase: cursor.phase,
        lastEventAt: cursor.lastEventAt,
        generatingStartedAt: cursor.requestStartedAt,
        mode: cursor.mode,
        isSubAgent: cursor.isSubAgent,
        responses: cursor.responses,
        actions: cursor.actions
      )
    }

    // 2. SQLite sources (Antigravity full protobuf parser, MiniMax Code incl. advisor calls, OpenCode, graceful fallback)
    for (source, dbPath) in cachedDBs where enabledSources.contains(source) {
      if source == .antigravity {
        let cursor = antigravityCursors[dbPath] ?? {
          let c = AntigravityConversationCursor(dbPath: dbPath)
          antigravityCursors[dbPath] = c
          return c
        }()
        let (st, news) = cursor.scan(seenKeys: &seenSQLiteKeys, configMode: configModes[.antigravity] ?? ExecutionModeInfo(), now: now)
        if let st { agents[st.agentID] = st }
        allNewResponses.append(contentsOf: news)
      } else if source == .minimaxCode {
        if let sig = fileSignature(path: dbPath) {
          if let cached = sqliteMetaCache[dbPath],
             cached.dbMtime == sig.dbMtime, cached.walMtime == sig.walMtime, cached.walSize == sig.walSize {
            for st in cached.states { agents[st.agentID] = st }
          } else {
            let (states, news) = MinimaxCodeParser.parseDatabase(path: dbPath, seenKeys: &seenSQLiteKeys, now: now)
            sqliteMetaCache[dbPath] = (sig.dbMtime, sig.walMtime, sig.walSize, states)
            for st in states { agents[st.agentID] = st }
            allNewResponses.append(contentsOf: news)
          }
        }
      } else if source == .opencode {
        if let sig = fileSignature(path: dbPath) {
          if let cached = sqliteMetaCache[dbPath],
             cached.dbMtime == sig.dbMtime, cached.walMtime == sig.walMtime, cached.walSize == sig.walSize {
            for st in cached.states { agents[st.agentID] = st }
          } else {
            let (states, news) = parseOpenCodeDB(path: dbPath, now: now)
            sqliteMetaCache[dbPath] = (sig.dbMtime, sig.walMtime, sig.walSize, states)
            for st in states { agents[st.agentID] = st }
            allNewResponses.append(contentsOf: news)
          }
        }
      } else {
        // Record presence & graceful read for ZCode / Devin / Qoder IDE / OpenClaw
        if let attrs = try? FileManager.default.attributesOfItem(atPath: dbPath),
           let mtime = attrs[.modificationDate] as? Date {
          let agentID = "\(source.rawValue):\(dbPath)"
          let age = now.timeIntervalSince(mtime)
          agents[agentID] = ParsedAgentState(
            agentID: agentID,
            source: source,
            title: URL(fileURLWithPath: dbPath).deletingPathExtension().lastPathComponent,
            project: source.displayName,
            model: nil,
            provider: source.defaultVendor,
            phase: age <= 30 ? .generating : .idle,
            lastEventAt: mtime,
            generatingStartedAt: age <= 30 ? mtime : nil,
            mode: configModes[source] ?? ExecutionModeInfo(),
            isSubAgent: false,
            responses: [],
            actions: []
          )
        }
      }
    }

    return MultiSourceScanBatch(detectedSources: detectedSources, agents: agents, newResponses: allNewResponses)
  }

  private func discover(enabledSources: Set<AgentSource>, customFolders: [String: [String]]) {
    let fm = FileManager.default
    var foundFiles: [(AgentSource, String, Date)] = []
    var foundDBs: [(AgentSource, String)] = []
    var detected = Set<AgentSource>()

    for source in AgentSource.allCases {
      let roots = source.defaultRootPaths + (customFolders[source.rawValue] ?? [])
      configModes[source] = ConfigModeReader.readModes(for: source)
      var sourceFound = false
      for root in roots {
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: root, isDirectory: &isDir) else { continue }
        if !isDir.boolValue {
          if root.hasSuffix(".sqlite") || root.hasSuffix(".db") || root.hasSuffix(".sqlite3") {
            foundDBs.append((source, root))
            sourceFound = true
          } else if root.hasSuffix(".jsonl") {
            let mtime = (try? fm.attributesOfItem(atPath: root)[.modificationDate] as? Date) ?? .distantPast
            foundFiles.append((source, root, mtime))
            sourceFound = true
          }
          continue
        }
        guard enabledSources.contains(source) || !sourceFound else { continue }
        let enumerator = fm.enumerator(
          at: URL(fileURLWithPath: root),
          includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
          options: [.skipsHiddenFiles, .skipsPackageDescendants]
        )
        var scanned = 0
        while let url = enumerator?.nextObject() as? URL {
          scanned += 1
          if scanned > 1500 { break }
          let ext = url.pathExtension.lowercased()
          if ext == "jsonl" {
            let mtime = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if source == .claudeDesktop && !url.path.lowercased().contains("desktop") && !url.path.lowercased().contains("cowork") {
              continue
            }
            foundFiles.append((source, url.path, mtime))
            sourceFound = true
          } else if source == .antigravity {
            guard AntigravityConversationCursor.isUUIDConversationDB(path: url.path) else { continue }
            if url.path.contains("-backup") { continue }
            if let vals = try? url.resourceValues(forKeys: [.isSymbolicLinkKey]), vals.isSymbolicLink == true { continue }
            foundDBs.append((source, url.path))
            sourceFound = true
          } else if source.isSQLitePrimary && (ext == "sqlite" || ext == "db" || ext == "sqlite3") {
            let name = url.lastPathComponent
            if name.hasPrefix("backup") || name.contains("session-index") || name.contains("usage-state") { continue }
            foundDBs.append((source, url.path))
            sourceFound = true
          }
        }
      }
      if sourceFound { detected.insert(source) }
    }

    // Cap to the 120 most recently modified JSONL files to keep memory & CPU low (matching v1.12.0 optimization).
    let sortedFiles = foundFiles.sorted { $0.2 > $1.2 }.prefix(120)
    self.cachedFiles = sortedFiles.map { ($0.0, $0.1) }
    var uniqueDBs = Set<String>()
    let dedupedDBs = foundDBs.filter { uniqueDBs.insert("\($0.0.rawValue):\($0.1)").inserted }
    let agDBs = dedupedDBs
      .filter { $0.0 == .antigravity }
      .map { ($0, AntigravityConversationCursor.latestModificationDate(dbPath: $0.1)) }
      .sorted { $0.1 > $1.1 }
      .prefix(24)
      .map { $0.0 }
    let otherDBs = dedupedDBs.filter { $0.0 != .antigravity }
    self.cachedDBs = otherDBs + agDBs
    self.detectedSources = detected
    let activeKeys = Set(self.cachedFiles.map { "\($0.0.rawValue):\($0.1)" })
    self.cursors = self.cursors.filter { activeKeys.contains($0.key) }
    let activeAGKeys = Set(agDBs.map { $0.1 })
    self.antigravityCursors = self.antigravityCursors.filter { activeAGKeys.contains($0.key) }
    let activeOtherKeys = Set(otherDBs.map { $0.1 })
    self.sqliteMetaCache = self.sqliteMetaCache.filter { activeOtherKeys.contains($0.key) }
  }

  private func parseOpenCodeDB(path: String, now: Date) -> ([ParsedAgentState], [NormalizedResponse]) {
    guard let db = SQLiteReadOnlyHelper.openReadOnly(path: path) else { return ([], []) }
    defer { sqlite3_close(db) }
    let cols = SQLiteReadOnlyHelper.tableColumns(db: db, table: "message")
    guard cols.contains("session_id"), cols.contains("data"), cols.contains("time_created") else { return ([], []) }
    let cutoffMs = Int64(now.addingTimeInterval(-86400 * 7).timeIntervalSince1970 * 1000)
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, "SELECT id, session_id, time_created, data FROM message WHERE time_created >= ? ORDER BY time_created ASC LIMIT 500", -1, &stmt, nil) == SQLITE_OK else {
      return ([], [])
    }
    defer { sqlite3_finalize(stmt) }
    sqlite3_bind_int64(stmt, 1, cutoffMs)

    var states: [String: ParsedAgentState] = [:]
    var news: [NormalizedResponse] = []
    while sqlite3_step(stmt) == SQLITE_ROW {
      let mid = SQLiteReadOnlyHelper.string(stmt, 0)
      let sid = SQLiteReadOnlyHelper.string(stmt, 1)
      let tsMs = SQLiteReadOnlyHelper.int64(stmt, 2)
      let jsonText = SQLiteReadOnlyHelper.string(stmt, 3)
      guard let data = jsonText.data(using: .utf8),
            let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            (obj["role"] as? String) == "assistant",
            let tokens = obj["tokens"] as? [String: Any] else { continue }
      let outTok = (tokens["output"] as? NSNumber)?.intValue ?? 0
      let inTok = (tokens["input"] as? NSNumber)?.intValue ?? 0
      let reasoning = (tokens["reasoning"] as? NSNumber)?.intValue ?? 0
      let cacheObj = tokens["cache"] as? [String: Any]
      let cached = (cacheObj?["read"] as? NSNumber)?.intValue ?? 0
      let cacheWrite = (cacheObj?["write"] as? NSNumber)?.intValue ?? 0
      let rawModel = obj["modelID"] as? String
      let providerId = obj["providerID"] as? String
      let endDate = Date(timeIntervalSince1970: Double(tsMs) / 1000.0)
      let timeObj = obj["time"] as? [String: Any]
      let completedMs = (timeObj?["completed"] as? NSNumber)?.doubleValue
      let createdMs = (timeObj?["created"] as? NSNumber)?.doubleValue ?? Double(tsMs)
      let endTime = completedMs.map { Date(timeIntervalSince1970: $0 / 1000.0) } ?? endDate
      let startTime = Date(timeIntervalSince1970: createdMs / 1000.0)
      let agentID = "opencode:\(sid)"
      var st = states[agentID] ?? ParsedAgentState(
        agentID: agentID, source: .opencode, title: "OpenCode \(sid.prefix(8))",
        project: "OpenCode", model: rawModel, provider: providerId,
        phase: .idle, lastEventAt: endTime, generatingStartedAt: nil,
        mode: ExecutionModeInfo(tier: PricingCatalog.tierHint(fromRawModel: rawModel) ?? .unknown),
        isSubAgent: false, responses: [], actions: []
      )
      if endTime > st.lastEventAt { st.lastEventAt = endTime }
      let key = "opencode:\(mid)"
      if (outTok > 0 || inTok > 0), seenSQLiteKeys.insert(key).inserted {
        let resp = NormalizedResponse(
          key: key, source: .opencode, agentID: agentID,
          sessionTitle: st.title, project: st.project,
          model: rawModel, provider: providerId,
          start: min(startTime, endTime.addingTimeInterval(-0.5)), firstContentAt: nil, end: endTime,
          inputTokens: inTok + cached + cacheWrite, cachedInputTokens: cached, cacheWriteTokens: cacheWrite,
          outputTokens: outTok, reasoningTokens: reasoning,
          executionTier: PricingCatalog.tierHint(fromRawModel: rawModel) ?? .unknown,
          reasoningEffort: .unknown, isAdvisor: false
        )
        if endTime >= now.addingTimeInterval(-1800) { st.responses.append(resp) }
        news.append(resp)
      }
      states[agentID] = st
    }
    return (Array(states.values), news)
  }
}
