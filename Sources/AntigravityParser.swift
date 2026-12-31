import Foundation
import SQLite3

/// Minimal zero-dependency protobuf wire-format decoder for Antigravity SQLite blobs (METRICS 4.8).
struct ProtobufWireReader {
  enum FieldValue {
    case varint(UInt64)
    case fixed64(UInt64)
    case bytes(ArraySlice<UInt8>)
    case fixed32(UInt32)
  }

  private let bytes: ArraySlice<UInt8>
  private var offset: Int

  init(_ data: Data) {
    self.bytes = ArraySlice([UInt8](data))
    self.offset = 0
  }

  init(_ slice: ArraySlice<UInt8>) {
    self.bytes = slice
    self.offset = slice.startIndex
  }

  var isAtEnd: Bool { offset >= bytes.endIndex }

  mutating func nextField() -> (number: Int, value: FieldValue)? {
    guard !isAtEnd else { return nil }
    guard let key = readVarint() else {
      offset = bytes.endIndex
      return nil
    }
    let fieldNumber = Int(key >> 3)
    let wireType = Int(key & 7)
    guard fieldNumber > 0 else {
      offset = bytes.endIndex
      return nil
    }
    switch wireType {
    case 0:
      guard let v = readVarint() else { offset = bytes.endIndex; return nil }
      return (fieldNumber, .varint(v))
    case 1:
      guard offset + 8 <= bytes.endIndex else { offset = bytes.endIndex; return nil }
      var val: UInt64 = 0
      for i in 0..<8 {
        val |= UInt64(bytes[offset + i]) << (UInt64(i) * 8)
      }
      offset += 8
      return (fieldNumber, .fixed64(val))
    case 2:
      guard let len = readVarint(), len <= UInt64(bytes.endIndex - offset) else {
        offset = bytes.endIndex
        return nil
      }
      let end = offset + Int(len)
      let slice = bytes[offset..<end]
      offset = end
      return (fieldNumber, .bytes(slice))
    case 5:
      guard offset + 4 <= bytes.endIndex else { offset = bytes.endIndex; return nil }
      var val: UInt32 = 0
      for i in 0..<4 {
        val |= UInt32(bytes[offset + i]) << (UInt32(i) * 8)
      }
      offset += 4
      return (fieldNumber, .fixed32(val))
    default:
      offset = bytes.endIndex
      return nil
    }
  }

  private mutating func readVarint() -> UInt64? {
    var result: UInt64 = 0
    var shift: UInt64 = 0
    for _ in 0..<10 {
      guard offset < bytes.endIndex else { return nil }
      let b = bytes[offset]
      offset += 1
      result |= UInt64(b & 0x7F) << shift
      if (b & 0x80) == 0 { return result }
      shift += 7
    }
    return nil
  }

  static func decodeString(_ slice: ArraySlice<UInt8>) -> String {
    String(decoding: slice, as: UTF8.self)
  }

  static func decodeTimestamp(_ slice: ArraySlice<UInt8>) -> Date? {
    var reader = ProtobufWireReader(slice)
    var seconds: Int64 = 0
    var nanos: Int64 = 0
    while let field = reader.nextField() {
      switch (field.number, field.value) {
      case (1, .varint(let v)):
        seconds = Int64(bitPattern: v)
      case (2, .varint(let v)):
        nanos = Int64(bitPattern: v)
      default:
        break
      }
    }
    guard seconds > 0 else { return nil }
    let validNanos = (0...999_999_999).contains(nanos) ? nanos : 0
    let ms = Double(seconds) * 1000.0 + Double(validNanos / 1_000_000)
    return Date(timeIntervalSince1970: ms / 1000.0)
  }

  static func decodePackedUInt32(_ slice: ArraySlice<UInt8>) -> [Int] {
    var out: [Int] = []
    var idx = slice.startIndex
    while idx < slice.endIndex {
      var val: UInt64 = 0
      var shift: UInt64 = 0
      var ok = false
      for _ in 0..<10 {
        guard idx < slice.endIndex else { break }
        let b = slice[idx]
        idx += 1
        val |= UInt64(b & 0x7F) << shift
        if (b & 0x80) == 0 { ok = true; break }
        shift += 7
      }
      guard ok else { break }
      if val <= UInt64(Int.max) { out.append(Int(val)) }
    }
    return out
  }
}

/// Incremental per-DB reader for Antigravity SQLite conversations (METRICS 4.8 & 5.4).
final class AntigravityConversationCursor {
  struct ModelMeta {
    var responseModel: String?
    var displayName: String?
    var preferred: String? {
      if let r = responseModel, !r.isEmpty { return r }
      if let d = displayName, !d.isEmpty { return d }
      return nil
    }
  }

  struct ExecMeta {
    var idx: Int
    var terminationReason: Int
    var lastStepIdx: Int
    var modelName: String?
    var thinkingLevel: Int
  }

  struct StepRecord {
    var idx: Int
    var stepType: Int
    var status: Int
    var createdAt: Date?
    var finishedAt: Date?
    var lastChunkAt: Date?
    var completedAt: Date?
    var inputTokens: Int = 0
    var outputTokens: Int = 0
    var cacheReadTokens: Int = 0
    var thinkingTokens: Int = 0
    var responseOutputTokens: Int = 0
    var messageID: String?
    var responseID: String?
    var serviceTier: String?
    var hasUsage: Bool = false

    var hasAnyUsage: Bool {
      hasUsage && (inputTokens > 0 || outputTokens > 0 || cacheReadTokens > 0 || thinkingTokens > 0 || responseOutputTokens > 0)
    }

    var latestValidTimestamp: Date? {
      [createdAt, finishedAt, lastChunkAt, completedAt].compactMap { $0 }.max()
    }
  }

  private static let openStatuses: Set<Int> = [1, 2, 8, 9, 11]
  private static let errorStatuses: Set<Int> = [6, 7, 12]
  private static let maxBlobBytes = 1_048_576
  private static let maxSkimBytes = 67_108_864
  private static let maxSkimReads = 4096

  let dbPath: String
  let conversationID: String
  private var fileIdentity: UInt64 = 0
  private var lastDBMtime: Date = .distantPast
  private var lastWALMtime: Date = .distantPast
  private var lastWALSize: UInt64 = 0
  private var hasSeeded = false

  private var lastStepIdx: Int = -1
  private var lastGenIdx: Int = -1
  private var lastExecIdx: Int = -1
  private var openStepIndices: Set<Int> = []
  private var hasTrajectoryMeta = false

  private var createdAt: Date?
  private var project: String = "Antigravity"
  private var isSubAgent = false
  private var latestStep: StepRecord?
  private var latestEventAt: Date = .distantPast

  private var genByStepIdx: [Int: (genIdx: Int, meta: ModelMeta)] = [:]
  private var execMetas: [ExecMeta] = []
  private var plannerSteps: [Int: StepRecord] = [:]
  private var toolActions: [Int: ToolAction] = [:]
  private var emittedResponseKeys: [String: (model: String?, end: Date, output: Int)] = [:]
  private var cachedResponses: [NormalizedResponse] = []

  init(dbPath: String) {
    self.dbPath = dbPath
    self.conversationID = URL(fileURLWithPath: dbPath).deletingPathExtension().lastPathComponent
    self.project = Self.fallbackProjectName(for: dbPath)
  }

  static func isUUIDConversationDB(path: String) -> Bool {
    let url = URL(fileURLWithPath: path)
    guard url.pathExtension.lowercased() == "db" else { return false }
    let stem = url.deletingPathExtension().lastPathComponent
    return UUID(uuidString: stem) != nil
  }

  static func latestModificationDate(dbPath: String) -> Date {
    let fm = FileManager.default
    let dbMod = (try? fm.attributesOfItem(atPath: dbPath)[.modificationDate] as? Date) ?? .distantPast
    let walPath = dbPath + "-wal"
    let walMod = (try? fm.attributesOfItem(atPath: walPath)[.modificationDate] as? Date) ?? .distantPast
    return max(dbMod, walMod)
  }

  static func fallbackProjectName(for dbPath: String) -> String {
    let url = URL(fileURLWithPath: dbPath)
    let storeDir = url.deletingLastPathComponent().deletingLastPathComponent()
    let parentName = storeDir.deletingLastPathComponent().lastPathComponent
    if parentName == "agy-sessions" || parentName == "sessions" {
      return "orca"
    }
    let name = storeDir.lastPathComponent
    return name.isEmpty ? "Antigravity" : name
  }

  func scan(seenKeys: inout Set<String>, configMode: ExecutionModeInfo, now: Date) -> (ParsedAgentState?, [NormalizedResponse]) {
    let fm = FileManager.default
    guard let dbAttrs = try? fm.attributesOfItem(atPath: dbPath) else { return (nil, []) }
    let identity = (dbAttrs[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
    let dbMtime = (dbAttrs[.modificationDate] as? Date) ?? .distantPast
    let walAttrs = try? fm.attributesOfItem(atPath: dbPath + "-wal")
    let walMtime = (walAttrs?[.modificationDate] as? Date) ?? .distantPast
    let walSize = (walAttrs?[.size] as? NSNumber)?.uint64Value ?? 0

    let identityChanged = hasSeeded && identity != fileIdentity
    if identityChanged {
      resetState()
    }

    let unchanged = hasSeeded && dbMtime == lastDBMtime && walMtime == lastWALMtime && walSize == lastWALSize
    var newlyEmitted: [NormalizedResponse] = []

    if !unchanged {
      guard let db = SQLiteReadOnlyHelper.openReadOnly(path: dbPath) else {
        return (buildState(configMode: configMode, now: now), [])
      }
      defer { sqlite3_close(db) }

      let stepCols = SQLiteReadOnlyHelper.tableColumns(db: db, table: "steps")
      guard stepCols.contains("idx"), stepCols.contains("step_type"),
            stepCols.contains("status"), stepCols.contains("metadata") else {
        return (nil, [])
      }

      if !hasTrajectoryMeta {
        readTrajectoryMetadata(db: db)
      }
      readGenMetadata(db: db)
      readExecutorMetadata(db: db)
      readSteps(db: db)

      fileIdentity = identity
      lastDBMtime = dbMtime
      lastWALMtime = walMtime
      lastWALSize = walSize
      hasSeeded = true

      newlyEmitted = rebuildResponses(seenKeys: &seenKeys, now: now)
    }

    let state = buildState(configMode: configMode, now: now)
    return (state, newlyEmitted)
  }

  private func resetState() {
    hasSeeded = false
    lastStepIdx = -1
    lastGenIdx = -1
    lastExecIdx = -1
    openStepIndices.removeAll()
    hasTrajectoryMeta = false
    createdAt = nil
    project = Self.fallbackProjectName(for: dbPath)
    isSubAgent = false
    latestStep = nil
    latestEventAt = .distantPast
    genByStepIdx.removeAll()
    execMetas.removeAll()
    plannerSteps.removeAll()
    toolActions.removeAll()
    emittedResponseKeys.removeAll()
    cachedResponses.removeAll()
  }

  private func readTrajectoryMetadata(db: OpaquePointer) {
    let cols = SQLiteReadOnlyHelper.tableColumns(db: db, table: "trajectory_metadata_blob")
    guard cols.contains("data") else { return }
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, "SELECT CASE WHEN length(data) <= 1048576 THEN data END FROM trajectory_metadata_blob ORDER BY rowid LIMIT 1", -1, &stmt, nil) == SQLITE_OK else { return }
    defer { sqlite3_finalize(stmt) }
    guard sqlite3_step(stmt) == SQLITE_ROW, let data = readBlob(stmt, col: 0) else { return }

    var reader = ProtobufWireReader(data)
    var workspaceURI: String?
    var fallbackWorkspaceURI: String?
    while let field = reader.nextField() {
      switch (field.number, field.value) {
      case (1, .bytes(let wsSlice)):
        if fallbackWorkspaceURI == nil {
          var sub = ProtobufWireReader(wsSlice)
          while let sf = sub.nextField() {
            if sf.number == 1, case .bytes(let s) = sf.value {
              fallbackWorkspaceURI = ProtobufWireReader.decodeString(s)
              break
            }
          }
        }
      case (2, .bytes(let tsSlice)):
        createdAt = ProtobufWireReader.decodeTimestamp(tsSlice)
        if let d = createdAt, d > latestEventAt { latestEventAt = d }
      case (5, .bytes(let s)):
        if !ProtobufWireReader.decodeString(s).isEmpty { isSubAgent = true }
      case (7, .bytes(let s)):
        if workspaceURI == nil {
          let uri = ProtobufWireReader.decodeString(s)
          if !uri.isEmpty { workspaceURI = uri }
        }
      case (8, .bytes):
        isSubAgent = true
      case (17, .varint(let v)):
        if Int64(bitPattern: v) > 0 { isSubAgent = true }
      default:
        break
      }
    }
    if let uri = workspaceURI ?? fallbackWorkspaceURI, let parsed = Self.projectBasename(from: uri) {
      project = parsed
    }
    hasTrajectoryMeta = true
  }

  private func readGenMetadata(db: OpaquePointer) {
    let cols = SQLiteReadOnlyHelper.tableColumns(db: db, table: "gen_metadata")
    guard cols.contains("idx"), cols.contains("data") else { return }
    let query = """
    SELECT idx, rowid,
           CASE WHEN length(data) <= 1048576 THEN data END,
           CASE WHEN typeof(data) = 'blob' THEN length(data) END
    FROM gen_metadata
    WHERE idx > ?
    ORDER BY idx, rowid
    """
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK else { return }
    defer { sqlite3_finalize(stmt) }
    sqlite3_bind_int64(stmt, 1, Int64(lastGenIdx))

    while sqlite3_step(stmt) == SQLITE_ROW {
      let genIdx = Int(sqlite3_column_int64(stmt, 0))
      let rowID = sqlite3_column_int64(stmt, 1)
      let blobLen = sqlite3_column_type(stmt, 3) == SQLITE_INTEGER ? Int(sqlite3_column_int64(stmt, 3)) : 0
      if genIdx > lastGenIdx { lastGenIdx = genIdx }

      var parsed: (indices: [Int], meta: ModelMeta)?
      if let data = readBlob(stmt, col: 2) {
        parsed = decodeGenMetadata(data)
      } else if blobLen >= 1 && blobLen <= Self.maxSkimBytes {
        parsed = skimLargeGenMetadata(db: db, rowID: rowID, length: blobLen)
      }
      if let parsed {
        for sIdx in parsed.indices {
          if let existing = genByStepIdx[sIdx], existing.genIdx < genIdx { continue }
          genByStepIdx[sIdx] = (genIdx, parsed.meta)
        }
      }
    }
  }

  private func decodeGenMetadata(_ data: Data) -> ([Int], ModelMeta) {
    var reader = ProtobufWireReader(data)
    var stepIndices: [Int] = []
    var meta = ModelMeta()
    while let field = reader.nextField() {
      switch (field.number, field.value) {
      case (1, .bytes(let cmSlice)):
        meta = ModelMeta()
        var cm = ProtobufWireReader(cmSlice)
        while let cf = cm.nextField() {
          switch (cf.number, cf.value) {
          case (19, .bytes(let s)):
            meta.responseModel = ProtobufWireReader.decodeString(s)
          case (21, .bytes(let s)):
            meta.displayName = ProtobufWireReader.decodeString(s)
          default:
            break
          }
        }
      case (2, .varint(let v)):
        if v <= UInt64(Int.max) { stepIndices.append(Int(v)) }
      case (2, .bytes(let slice)):
        stepIndices.append(contentsOf: ProtobufWireReader.decodePackedUInt32(slice))
      default:
        break
      }
    }
    return (stepIndices, meta)
  }

  private func skimLargeGenMetadata(db: OpaquePointer, rowID: Int64, length: Int) -> ([Int], ModelMeta)? {
    var blob: OpaquePointer?
    guard sqlite3_blob_open(db, "main", "gen_metadata", "data", rowID, 0, &blob) == SQLITE_OK, let blob else {
      return nil
    }
    defer { sqlite3_blob_close(blob) }

    var reads = 0
    func readBytes(offset: Int, count: Int) -> [UInt8]? {
      guard count >= 0, offset >= 0, offset + count <= length, reads < Self.maxSkimReads else { return nil }
      reads += 1
      if count == 0 { return [] }
      var buf = [UInt8](repeating: 0, count: count)
      let rc = buf.withUnsafeMutableBytes { raw -> Int32 in
        guard let base = raw.baseAddress else { return SQLITE_ERROR }
        return sqlite3_blob_read(blob, base, Int32(count), Int32(offset))
      }
      return rc == SQLITE_OK ? buf : nil
    }

    func readVarint(at offset: Int) -> (value: UInt64, nextOffset: Int)? {
      let avail = min(10, length - offset)
      guard avail > 0, let buf = readBytes(offset: offset, count: avail) else { return nil }
      var val: UInt64 = 0
      var shift: UInt64 = 0
      for i in 0..<buf.count {
        let b = buf[i]
        val |= UInt64(b & 0x7F) << shift
        if (b & 0x80) == 0 { return (val, offset + i + 1) }
        shift += 7
      }
      return nil
    }

    var offset = 0
    var stepIndices: [Int] = []
    var meta = ModelMeta()
    while offset < length {
      guard let (key, afterKey) = readVarint(at: offset) else { break }
      let fn = Int(key >> 3)
      let wt = Int(key & 7)
      guard fn > 0 else { break }
      offset = afterKey
      switch wt {
      case 0:
        guard let (v, next) = readVarint(at: offset) else { return nil }
        if fn == 2 && v <= UInt64(Int.max) { stepIndices.append(Int(v)) }
        offset = next
      case 1:
        offset += 8
      case 5:
        offset += 4
      case 2:
        guard let (len64, afterLen) = readVarint(at: offset), len64 <= UInt64(length - afterLen) else { return nil }
        let payloadLen = Int(len64)
        let payloadStart = afterLen
        offset = payloadStart + payloadLen
        if fn == 2 && payloadLen <= 65_536 {
          if let bytes = readBytes(offset: payloadStart, count: payloadLen) {
            stepIndices.append(contentsOf: ProtobufWireReader.decodePackedUInt32(ArraySlice(bytes)))
          }
        } else if fn == 1 {
          meta = ModelMeta()
          var sub = payloadStart
          let subEnd = payloadStart + payloadLen
          while sub < subEnd {
            guard let (ckey, cAfterKey) = readVarint(at: sub) else { break }
            let cfn = Int(ckey >> 3)
            let cwt = Int(ckey & 7)
            guard cfn > 0 else { break }
            sub = cAfterKey
            switch cwt {
            case 0:
              guard let (_, next) = readVarint(at: sub) else { return nil }
              sub = next
            case 1:
              sub += 8
            case 5:
              sub += 4
            case 2:
              guard let (clen64, cAfterLen) = readVarint(at: sub), clen64 <= UInt64(subEnd - cAfterLen) else { return nil }
              let clen = Int(clen64)
              if (cfn == 19 || cfn == 21) && clen >= 1 && clen <= 4096 {
                if let bytes = readBytes(offset: cAfterLen, count: clen) {
                  let str = ProtobufWireReader.decodeString(ArraySlice(bytes))
                  if cfn == 19 { meta.responseModel = str }
                  else { meta.displayName = str }
                }
              }
              sub = cAfterLen + clen
            default:
              sub = subEnd
            }
          }
        }
      default:
        return nil
      }
    }
    return (stepIndices, meta)
  }

  private func readExecutorMetadata(db: OpaquePointer) {
    let cols = SQLiteReadOnlyHelper.tableColumns(db: db, table: "executor_metadata")
    guard cols.contains("idx"), cols.contains("data") else { return }
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, "SELECT idx, CASE WHEN length(data) <= 1048576 THEN data END FROM executor_metadata WHERE idx > ? ORDER BY idx, rowid", -1, &stmt, nil) == SQLITE_OK else { return }
    defer { sqlite3_finalize(stmt) }
    sqlite3_bind_int64(stmt, 1, Int64(lastExecIdx))

    while sqlite3_step(stmt) == SQLITE_ROW {
      let eIdx = Int(sqlite3_column_int64(stmt, 0))
      if eIdx > lastExecIdx { lastExecIdx = eIdx }
      guard let data = readBlob(stmt, col: 1) else { continue }
      var reader = ProtobufWireReader(data)
      var termReason = 0
      var lastStep = 0
      var modelName: String?
      var thinkingLevel = 0
      while let f = reader.nextField() {
        switch (f.number, f.value) {
        case (1, .varint(let v)):
          termReason = Int(Int64(bitPattern: v))
        case (3, .varint(let v)):
          lastStep = Int(Int64(bitPattern: v))
        case (10, .bytes(let ccSlice)):
          var cc = ProtobufWireReader(ccSlice)
          while let cf = cc.nextField() {
            if cf.number == 1, case .bytes(let pcSlice) = cf.value {
              var pc = ProtobufWireReader(pcSlice)
              while let pf = pc.nextField() {
                switch (pf.number, pf.value) {
                case (28, .bytes(let s)):
                  let m = ProtobufWireReader.decodeString(s)
                  if !m.isEmpty { modelName = m }
                case (56, .bytes(let ovSlice)):
                  var ov = ProtobufWireReader(ovSlice)
                  while let of = ov.nextField() {
                    if of.number == 19, case .varint(let tv) = of.value {
                      thinkingLevel = Int(Int64(bitPattern: tv))
                    }
                  }
                default:
                  break
                }
              }
            }
          }
        default:
          break
        }
      }
      execMetas.append(ExecMeta(idx: eIdx, terminationReason: termReason, lastStepIdx: lastStep, modelName: modelName, thinkingLevel: thinkingLevel))
    }
  }

  private func readSteps(db: OpaquePointer) {
    var whereClause = "idx > \(lastStepIdx)"
    if !openStepIndices.isEmpty {
      let inList = openStepIndices.sorted().map(String.init).joined(separator: ",")
      whereClause = "(\(whereClause) OR idx IN (\(inList)))"
    }
    let query = "SELECT idx, step_type, status, CASE WHEN length(metadata) <= 1048576 THEN metadata END FROM steps WHERE \(whereClause) ORDER BY idx, rowid"
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK else { return }
    defer { sqlite3_finalize(stmt) }

    while sqlite3_step(stmt) == SQLITE_ROW {
      let idx = Int(sqlite3_column_int64(stmt, 0))
      let stepType = Int(sqlite3_column_int64(stmt, 1))
      let status = Int(sqlite3_column_int64(stmt, 2))
      guard let data = readBlob(stmt, col: 3) else {
        if idx > lastStepIdx { lastStepIdx = idx }
        continue
      }
      let step = decodeStepMetadata(idx: idx, stepType: stepType, status: status, data: data)
      if idx > lastStepIdx { lastStepIdx = idx }

      // Fork copied-history guard (METRICS 4.8)
      if let convCreated = createdAt, let stepCreated = step.createdAt,
         stepCreated.timeIntervalSince(convCreated) < -2.0 {
        continue
      }

      if let ts = step.latestValidTimestamp, ts > latestEventAt {
        latestEventAt = ts
      }

      if Self.openStatuses.contains(status) {
        openStepIndices.insert(idx)
      } else {
        openStepIndices.remove(idx)
      }

      if latestStep == nil || idx >= (latestStep?.idx ?? -1) {
        latestStep = step
      }

      if stepType == 15 {
        plannerSteps[idx] = step
      } else if stepType != 14 {
        // Track tool step timing for 7-dim performance score
        if let start = step.createdAt {
          let end = Self.openStatuses.contains(status) ? nil : (step.completedAt ?? step.finishedAt)
          let failed: Bool? = end == nil ? nil : (status == 7)
          toolActions[idx] = ToolAction(callID: "ag:\(idx)", name: "tool_\(stepType)", callAt: start, resultAt: end, failed: failed)
        }
      }
    }
  }

  private func decodeStepMetadata(idx: Int, stepType: Int, status: Int, data: Data) -> StepRecord {
    var rec = StepRecord(idx: idx, stepType: stepType, status: status)
    var reader = ProtobufWireReader(data)
    while let f = reader.nextField() {
      switch (f.number, f.value) {
      case (1, .bytes(let s)): rec.createdAt = ProtobufWireReader.decodeTimestamp(s)
      case (7, .bytes(let s)): rec.finishedAt = ProtobufWireReader.decodeTimestamp(s)
      case (8, .bytes(let s)): rec.completedAt = ProtobufWireReader.decodeTimestamp(s)
      case (22, .bytes(let s)): rec.lastChunkAt = ProtobufWireReader.decodeTimestamp(s)
      case (9, .bytes(let uSlice)):
        rec.hasUsage = true
        var u = ProtobufWireReader(uSlice)
        while let uf = u.nextField() {
          switch (uf.number, uf.value) {
          case (2, .varint(let v)): rec.inputTokens = Int(min(UInt64(Int.max), v))
          case (3, .varint(let v)): rec.outputTokens = Int(min(UInt64(Int.max), v))
          case (5, .varint(let v)): rec.cacheReadTokens = Int(min(UInt64(Int.max), v))
          case (7, .bytes(let s)):
            let str = ProtobufWireReader.decodeString(s)
            if !str.isEmpty { rec.messageID = str }
          case (9, .varint(let v)): rec.thinkingTokens = Int(min(UInt64(Int.max), v))
          case (10, .varint(let v)): rec.responseOutputTokens = Int(min(UInt64(Int.max), v))
          case (11, .bytes(let s)):
            let str = ProtobufWireReader.decodeString(s)
            if !str.isEmpty { rec.responseID = str }
          case (13, .bytes(let s)):
            let str = ProtobufWireReader.decodeString(s)
            if !str.isEmpty { rec.serviceTier = str }
          default:
            break
          }
        }
      default:
        break
      }
    }
    return rec
  }

  private func resolveModel(forStepIdx stepIdx: Int) -> String? {
    if let meta = genByStepIdx[stepIdx]?.meta.preferred {
      return meta
    }
    let candidate = execMetas
      .filter { $0.lastStepIdx >= stepIdx && ($0.modelName?.isEmpty == false) }
      .sorted { $0.lastStepIdx == $1.lastStepIdx ? $0.idx < $1.idx : $0.lastStepIdx < $1.lastStepIdx }
      .first
    return candidate?.modelName
  }

  private func rebuildResponses(seenKeys: inout Set<String>, now: Date) -> [NormalizedResponse] {
    var newlyEmitted: [NormalizedResponse] = []
    var rebuilt: [NormalizedResponse] = []

    for idx in plannerSteps.keys.sorted() {
      guard let step = plannerSteps[idx] else { continue }
      guard !Self.openStatuses.contains(step.status), step.hasAnyUsage else { continue }
      guard step.inputTokens <= 10_000_000, step.outputTokens <= 10_000_000,
            step.cacheReadTokens <= 10_000_000, step.thinkingTokens <= 10_000_000,
            step.responseOutputTokens <= 10_000_000 else { continue }
      guard let end = step.finishedAt ?? step.lastChunkAt ?? step.completedAt ?? step.latestValidTimestamp else { continue }
      let isError = Self.errorStatuses.contains(step.status)
      let start: Date = {
        if isError { return end.addingTimeInterval(-0.5) }
        if let s = step.createdAt, s <= end { return s }
        return end.addingTimeInterval(-0.5)
      }()
      guard end.timeIntervalSince(start) <= 900 else { continue }

      let key: String
      if let rid = step.responseID, !rid.isEmpty { key = rid }
      else if let mid = step.messageID, !mid.isEmpty { key = mid }
      else { key = "antigravity:\(conversationID):\(idx)" }

      let model = resolveModel(forStepIdx: idx)
      let output = step.outputTokens > 0 ? step.outputTokens : (step.thinkingTokens + step.responseOutputTokens)
      let input = step.inputTokens + step.cacheReadTokens
      let tier = ConfigModeReader.parseTier(step.serviceTier, provider: "google")

      let resp = NormalizedResponse(
        key: key,
        source: .antigravity,
        agentID: dbPath,
        sessionTitle: "Antigravity \(conversationID.prefix(8))",
        project: project,
        model: model,
        provider: PricingCatalog.shared.vendor(for: model, fallbackSource: .antigravity),
        start: min(start, end.addingTimeInterval(-0.5)),
        firstContentAt: nil,
        end: end,
        inputTokens: input,
        cachedInputTokens: step.cacheReadTokens,
        cacheWriteTokens: 0,
        outputTokens: output,
        reasoningTokens: step.thinkingTokens,
        executionTier: tier,
        reasoningEffort: .unknown,
        isAdvisor: false
      )

      if !isError {
        rebuilt.append(resp)
      }

      if emittedResponseKeys[key] == nil {
        if seenKeys.insert(key).inserted {
          emittedResponseKeys[key] = (model, end, output)
          newlyEmitted.append(resp)
        } else {
          emittedResponseKeys[key] = (model, end, output)
        }
      }
    }

    // Keep in-memory response history bounded (last 80 responses) to prevent unbounded growth.
    if rebuilt.count > 80 {
      cachedResponses = Array(rebuilt.suffix(80))
    } else {
      cachedResponses = rebuilt
    }
    if toolActions.count > 120 {
      let keep = Set(toolActions.keys.sorted().suffix(120))
      toolActions = toolActions.filter { keep.contains($0.key) }
    }
    if plannerSteps.count > 240 {
      let keep = Set(plannerSteps.keys.sorted().suffix(240))
      plannerSteps = plannerSteps.filter { keep.contains($0.key) }
    }
    if genByStepIdx.count > 240 {
      let keep = Set(genByStepIdx.keys.sorted().suffix(240))
      genByStepIdx = genByStepIdx.filter { keep.contains($0.key) }
    }
    if emittedResponseKeys.count > 400 {
      let keep = emittedResponseKeys.sorted { $0.value.end > $1.value.end }.prefix(400)
      var trimmed: [String: (model: String?, end: Date, output: Int)] = [:]
      for (k, v) in keep { trimmed[k] = v }
      emittedResponseKeys = trimmed
    }
    return newlyEmitted
  }

  private func buildState(configMode: ExecutionModeInfo, now: Date) -> ParsedAgentState? {
    guard hasSeeded || !cachedResponses.isEmpty else { return nil }
    let recentCutoff = now.addingTimeInterval(-1800)
    let recentResponses = cachedResponses.filter { $0.end >= recentCutoff }
    let latestModel = cachedResponses.last(where: { $0.model?.isEmpty == false })?.model
      ?? execMetas.last(where: { $0.modelName?.isEmpty == false })?.modelName

    var mode = configMode
    if let tierStr = plannerSteps.keys.sorted().compactMap({ plannerSteps[$0]?.serviceTier }).last {
      let parsed = ConfigModeReader.parseTier(tierStr, provider: "google")
      if parsed != .unknown {
        mode.tier = parsed
        mode.tierFromConfig = false
      }
    }

    let (phase, genStart) = evaluatePhase()
    let recentActions = toolActions.keys.sorted().suffix(64).compactMap { toolActions[$0] }

    return ParsedAgentState(
      agentID: dbPath,
      source: .antigravity,
      title: "Antigravity \(conversationID.prefix(8))",
      project: project,
      model: latestModel,
      provider: PricingCatalog.shared.vendor(for: latestModel, fallbackSource: .antigravity),
      phase: phase,
      lastEventAt: latestEventAt,
      generatingStartedAt: genStart,
      mode: mode,
      isSubAgent: isSubAgent,
      responses: recentResponses,
      actions: recentActions
    )
  }

  private func evaluatePhase() -> (AgentPhase, Date?) {
    guard let latest = latestStep else { return (.idle, nil) }
    if execMetas.contains(where: { $0.terminationReason != 0 && $0.lastStepIdx >= latest.idx }) {
      return (.idle, nil)
    }
    if latest.stepType == 15 {
      if Self.openStatuses.contains(latest.status) {
        return (.generating, latest.createdAt)
      }
      return (.idle, nil)
    }
    if latest.stepType == 14 {
      if Self.errorStatuses.contains(latest.status) {
        return (.idle, nil)
      }
      return (.generating, latest.createdAt)
    }
    if Self.openStatuses.contains(latest.status) {
      return (.tools, nil)
    }
    if latest.status == 3 {
      return (.generating, latest.completedAt ?? latest.createdAt)
    }
    return (.idle, nil)
  }

  private func readBlob(_ stmt: OpaquePointer?, col: Int32) -> Data? {
    guard let stmt, sqlite3_column_type(stmt, col) == SQLITE_BLOB else { return nil }
    let count = Int(sqlite3_column_bytes(stmt, col))
    guard count > 0, count <= Self.maxBlobBytes, let ptr = sqlite3_column_blob(stmt, col) else { return nil }
    return Data(bytes: ptr, count: count)
  }

  static func projectBasename(from uri: String) -> String? {
    var s = uri.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !s.isEmpty else { return nil }
    if let range = s.range(of: #"^[A-Za-z][A-Za-z0-9+.-]+://"#, options: .regularExpression) {
      s = String(s[range.upperBound...])
      if !s.hasPrefix("/"), let slash = s.firstIndex(of: "/") {
        s = String(s[slash...])
      }
    }
    if let decoded = s.removingPercentEncoding { s = decoded }
    let parts = s.split(whereSeparator: { $0 == "/" || $0 == "\\" })
    return parts.last.map(String.init)
  }
}
