import Foundation
import SQLite3

struct DailySourceStats: Sendable {
  let day: String
  let source: AgentSource
  var inputTokens: Int
  var cachedInputTokens: Int
  var cacheWriteTokens: Int
  var outputTokens: Int
  var reasoningTokens: Int
  var requests: Int
  var measuredOutput: Int
  var measuredSeconds: Double
  var peakTPS: Double
  var costUSD: Double
}

struct ModelUsageSummary: Identifiable, Sendable {
  let source: AgentSource
  let model: String
  var id: String { "\(source.rawValue):\(model)" }
  var outputTokens: Int
  var inputTokens: Int
  var requests: Int
  var measuredOutput: Int
  var measuredSeconds: Double
  var costUSD: Double
  var avgPerfScore: Double?
  var avgTPS: Double { measuredSeconds > 0 ? Double(measuredOutput) / measuredSeconds : 0 }
}

struct DayBucketSummary: Identifiable, Sendable {
  let day: String
  var id: String { day }
  var inputTokens: Int
  var outputTokens: Int
  var requests: Int
  var measuredOutput: Int
  var measuredSeconds: Double
  var peakTPS: Double
  var costUSD: Double
  var rxBytes: UInt64
  var txBytes: UInt64
  var totalTokens: Int { inputTokens + outputTokens }
  var avgTPS: Double { measuredSeconds > 0 ? Double(measuredOutput) / measuredSeconds : 0 }
}

struct PeriodReportSummary: Sendable {
  let startDay: String
  let endDay: String
  let activeDays: Int
  let totalInputTokens: Int
  let totalOutputTokens: Int
  let totalRequests: Int
  let totalMeasuredOutput: Int
  let totalMeasuredSeconds: Double
  let peakTPS: Double
  let totalCostUSD: Double
  let totalRxBytes: UInt64
  let totalTxBytes: UInt64
  let dailyBuckets: [DayBucketSummary]
  let bySource: [AgentSource: DailySourceStats]
  let byModel: [ModelUsageSummary]

  var totalTokens: Int { totalInputTokens + totalOutputTokens }
  var avgTPS: Double { totalMeasuredSeconds > 0 ? Double(totalMeasuredOutput) / totalMeasuredSeconds : 0 }
}

final class HistoryStore: @unchecked Sendable {
  private let lock = NSLock()
  private var db: OpaquePointer?
  let dbPath: String

  static func defaultPath() -> String {
    let fm = FileManager.default
    let home = fm.homeDirectoryForCurrentUser
    let base = home.appendingPathComponent("Library/Application Support/AgentSignal")
    try? fm.createDirectory(at: base, withIntermediateDirectories: true)
    let dest = base.appendingPathComponent("history.sqlite")
    // Seamlessly migrate history from legacy CodexSignal directory on first run
    if !fm.fileExists(atPath: dest.path) {
      let legacyBase = home.appendingPathComponent("Library/Application Support/CodexSignal")
      let legacyDB = legacyBase.appendingPathComponent("history.sqlite")
      if fm.fileExists(atPath: legacyDB.path) {
        for suffix in ["", "-wal", "-shm"] {
          let src = URL(fileURLWithPath: legacyDB.path + suffix)
          let dst = URL(fileURLWithPath: dest.path + suffix)
          if fm.fileExists(atPath: src.path) && !fm.fileExists(atPath: dst.path) {
            try? fm.copyItem(at: src, to: dst)
          }
        }
      }
    }
    return dest.path
  }

  init(path: String = HistoryStore.defaultPath()) {
    self.dbPath = path
    let parent = URL(fileURLWithPath: path).deletingLastPathComponent()
    try? FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
    openAndMigrate()
  }

  deinit {
    if let db { sqlite3_close(db) }
  }

  static func dayKey(for date: Date) -> String {
    let cal = Calendar.current
    let c = cal.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
  }

  private func openAndMigrate() {
    guard sqlite3_open_v2(dbPath, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
      return
    }
    sqlite3_busy_timeout(db, 500)
    exec("PRAGMA journal_mode=WAL;")
    exec("PRAGMA cache_size=-2000;")
    exec("PRAGMA temp_store=MEMORY;")
    exec("PRAGMA mmap_size=0;")
    exec("""
    CREATE TABLE IF NOT EXISTS daily_usage (
      day TEXT NOT NULL,
      source TEXT NOT NULL,
      model TEXT NOT NULL,
      input_tokens INTEGER NOT NULL DEFAULT 0,
      cached_input INTEGER NOT NULL DEFAULT 0,
      cache_write INTEGER NOT NULL DEFAULT 0,
      output_tokens INTEGER NOT NULL DEFAULT 0,
      reasoning_tokens INTEGER NOT NULL DEFAULT 0,
      requests INTEGER NOT NULL DEFAULT 0,
      measured_output INTEGER NOT NULL DEFAULT 0,
      measured_seconds REAL NOT NULL DEFAULT 0,
      peak_tps REAL NOT NULL DEFAULT 0,
      cost_usd REAL NOT NULL DEFAULT 0,
      perf_sum REAL NOT NULL DEFAULT 0,
      perf_count INTEGER NOT NULL DEFAULT 0,
      PRIMARY KEY (day, source, model)
    );
    CREATE TABLE IF NOT EXISTS daily_traffic (
      day TEXT PRIMARY KEY,
      rx_bytes INTEGER NOT NULL DEFAULT 0,
      tx_bytes INTEGER NOT NULL DEFAULT 0
    );
    CREATE TABLE IF NOT EXISTS seen_responses (
      response_key TEXT PRIMARY KEY,
      day TEXT NOT NULL
    );
    """)
  }

  private func exec(_ sql: String) {
    guard let db else { return }
    sqlite3_exec(db, sql, nil, nil, nil)
  }

  func ingest(responses: [NormalizedResponse], pricing: PricingCatalog) {
    guard !responses.isEmpty else { return }
    lock.lock()
    defer { lock.unlock() }
    guard let db else { return }
    exec("BEGIN IMMEDIATE;")
    defer { exec("COMMIT;") }

    var insertSeen: OpaquePointer?
    var upsertUsage: OpaquePointer?
    guard sqlite3_prepare_v2(db, "INSERT OR IGNORE INTO seen_responses(response_key, day) VALUES (?, ?)", -1, &insertSeen, nil) == SQLITE_OK,
          sqlite3_prepare_v2(db, """
            INSERT INTO daily_usage (day, source, model, input_tokens, cached_input, cache_write, output_tokens, reasoning_tokens, requests, measured_output, measured_seconds, peak_tps, cost_usd)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, 1, ?, ?, ?, ?)
            ON CONFLICT(day, source, model) DO UPDATE SET
              input_tokens = input_tokens + excluded.input_tokens,
              cached_input = cached_input + excluded.cached_input,
              cache_write = cache_write + excluded.cache_write,
              output_tokens = output_tokens + excluded.output_tokens,
              reasoning_tokens = reasoning_tokens + excluded.reasoning_tokens,
              requests = requests + 1,
              measured_output = measured_output + excluded.measured_output,
              measured_seconds = measured_seconds + excluded.measured_seconds,
              peak_tps = MAX(peak_tps, excluded.peak_tps),
              cost_usd = cost_usd + excluded.cost_usd
          """, -1, &upsertUsage, nil) == SQLITE_OK else {
      if let insertSeen { sqlite3_finalize(insertSeen) }
      if let upsertUsage { sqlite3_finalize(upsertUsage) }
      return
    }
    defer {
      sqlite3_finalize(insertSeen)
      sqlite3_finalize(upsertUsage)
    }

    for r in responses {
      let day = Self.dayKey(for: r.end)
      sqlite3_reset(insertSeen)
      sqlite3_bind_text(insertSeen, 1, (r.key as NSString).utf8String, -1, nil)
      sqlite3_bind_text(insertSeen, 2, (day as NSString).utf8String, -1, nil)
      guard sqlite3_step(insertSeen) == SQLITE_DONE, sqlite3_changes(db) > 0 else { continue }

      let modelName = (r.model?.isEmpty == false ? r.model! : "unknown")
      let dur = r.durationSeconds
      let tps = dur > 0 ? Double(r.outputTokens) / dur : 0
      let cost = pricing.costUSD(for: r) ?? 0

      sqlite3_reset(upsertUsage)
      sqlite3_bind_text(upsertUsage, 1, (day as NSString).utf8String, -1, nil)
      sqlite3_bind_text(upsertUsage, 2, (r.source.rawValue as NSString).utf8String, -1, nil)
      sqlite3_bind_text(upsertUsage, 3, (modelName as NSString).utf8String, -1, nil)
      sqlite3_bind_int64(upsertUsage, 4, Int64(r.inputTokens))
      sqlite3_bind_int64(upsertUsage, 5, Int64(r.cachedInputTokens))
      sqlite3_bind_int64(upsertUsage, 6, Int64(r.cacheWriteTokens))
      sqlite3_bind_int64(upsertUsage, 7, Int64(r.outputTokens))
      sqlite3_bind_int64(upsertUsage, 8, Int64(r.reasoningTokens))
      sqlite3_bind_int64(upsertUsage, 9, Int64(r.outputTokens))
      sqlite3_bind_double(upsertUsage, 10, dur)
      sqlite3_bind_double(upsertUsage, 11, tps)
      sqlite3_bind_double(upsertUsage, 12, cost)
      sqlite3_step(upsertUsage)
    }
  }

  func recordPerfSample(day: String, source: AgentSource, model: String, score: Double) {
    guard score.isFinite, score > 0 else { return }
    lock.lock(); defer { lock.unlock() }
    guard let db else { return }
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, """
      UPDATE daily_usage SET perf_sum = perf_sum + ?, perf_count = perf_count + 1
      WHERE day = ? AND source = ? AND model = ?
    """, -1, &stmt, nil) == SQLITE_OK else { return }
    defer { sqlite3_finalize(stmt) }
    sqlite3_bind_double(stmt, 1, score)
    sqlite3_bind_text(stmt, 2, (day as NSString).utf8String, -1, nil)
    sqlite3_bind_text(stmt, 3, (source.rawValue as NSString).utf8String, -1, nil)
    sqlite3_bind_text(stmt, 4, (model as NSString).utf8String, -1, nil)
    sqlite3_step(stmt)
  }

  func addTraffic(day: String, rxDelta: UInt64, txDelta: UInt64) {
    guard rxDelta > 0 || txDelta > 0 else { return }
    lock.lock(); defer { lock.unlock() }
    guard let db else { return }
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, """
      INSERT INTO daily_traffic (day, rx_bytes, tx_bytes) VALUES (?, ?, ?)
      ON CONFLICT(day) DO UPDATE SET
        rx_bytes = rx_bytes + excluded.rx_bytes,
        tx_bytes = tx_bytes + excluded.tx_bytes
    """, -1, &stmt, nil) == SQLITE_OK else { return }
    defer { sqlite3_finalize(stmt) }
    sqlite3_bind_text(stmt, 1, (day as NSString).utf8String, -1, nil)
    sqlite3_bind_int64(stmt, 2, Int64(bitPattern: rxDelta))
    sqlite3_bind_int64(stmt, 3, Int64(bitPattern: txDelta))
    sqlite3_step(stmt)
  }

  func todayTraffic(day: String) -> (rx: UInt64, tx: UInt64) {
    lock.lock(); defer { lock.unlock() }
    guard let db else { return (0, 0) }
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, "SELECT rx_bytes, tx_bytes FROM daily_traffic WHERE day = ?", -1, &stmt, nil) == SQLITE_OK else { return (0, 0) }
    defer { sqlite3_finalize(stmt) }
    sqlite3_bind_text(stmt, 1, (day as NSString).utf8String, -1, nil)
    if sqlite3_step(stmt) == SQLITE_ROW {
      return (UInt64(max(0, sqlite3_column_int64(stmt, 0))), UInt64(max(0, sqlite3_column_int64(stmt, 1))))
    }
    return (0, 0)
  }

  func todayPeakTPS(day: String) -> Double {
    lock.lock(); defer { lock.unlock() }
    guard let db else { return 0 }
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, "SELECT COALESCE(MAX(peak_tps), 0) FROM daily_usage WHERE day = ?", -1, &stmt, nil) == SQLITE_OK else { return 0 }
    defer { sqlite3_finalize(stmt) }
    sqlite3_bind_text(stmt, 1, (day as NSString).utf8String, -1, nil)
    return sqlite3_step(stmt) == SQLITE_ROW ? sqlite3_column_double(stmt, 0) : 0
  }

  func todayBySource(day: String) -> [AgentSource: DailySourceStats] {
    let report = queryPeriod(startDay: day, endDay: day, sourceFilter: nil)
    return report.bySource
  }

  func baseline14dPerfScore(source: AgentSource, model: String, today: String) -> Double? {
    lock.lock(); defer { lock.unlock() }
    guard let db else { return nil }
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, """
      SELECT SUM(perf_sum), SUM(perf_count) FROM daily_usage
      WHERE source = ? AND model = ? AND day < ? AND day >= date(?, '-14 days') AND perf_count > 0
    """, -1, &stmt, nil) == SQLITE_OK else { return nil }
    defer { sqlite3_finalize(stmt) }
    sqlite3_bind_text(stmt, 1, (source.rawValue as NSString).utf8String, -1, nil)
    sqlite3_bind_text(stmt, 2, (model as NSString).utf8String, -1, nil)
    sqlite3_bind_text(stmt, 3, (today as NSString).utf8String, -1, nil)
    sqlite3_bind_text(stmt, 4, (today as NSString).utf8String, -1, nil)
    guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
    let count = sqlite3_column_int64(stmt, 1)
    guard count > 0 else { return nil }
    return sqlite3_column_double(stmt, 0) / Double(count)
  }

  func firstUsageDay() -> String? {
    lock.lock(); defer { lock.unlock() }
    guard let db else { return nil }
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, "SELECT MIN(day) FROM daily_usage", -1, &stmt, nil) == SQLITE_OK else { return nil }
    defer { sqlite3_finalize(stmt) }
    if sqlite3_step(stmt) == SQLITE_ROW, let ptr = sqlite3_column_text(stmt, 0) {
      return String(cString: ptr)
    }
    return nil
  }

  func queryPeriod(startDay: String, endDay: String, sourceFilter: AgentSource? = nil) -> PeriodReportSummary {
    lock.lock(); defer { lock.unlock() }
    var byDay: [String: DayBucketSummary] = [:]
    var bySource: [AgentSource: DailySourceStats] = [:]
    var byModel: [String: ModelUsageSummary] = [:]
    var modelPerfSums: [String: (Double, Int)] = [:]

    if let db {
      var sql = """
        SELECT day, source, model, input_tokens, cached_input, cache_write, output_tokens, reasoning_tokens,
               requests, measured_output, measured_seconds, peak_tps, cost_usd, perf_sum, perf_count
        FROM daily_usage
        WHERE day >= ? AND day <= ?
      """
      if sourceFilter != nil { sql += " AND source = ?" }
      sql += " ORDER BY day ASC"

      var stmt: OpaquePointer?
      if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
        sqlite3_bind_text(stmt, 1, (startDay as NSString).utf8String, -1, nil)
        sqlite3_bind_text(stmt, 2, (endDay as NSString).utf8String, -1, nil)
        if let src = sourceFilter {
          sqlite3_bind_text(stmt, 3, (src.rawValue as NSString).utf8String, -1, nil)
        }
        while sqlite3_step(stmt) == SQLITE_ROW {
          let day = SQLiteReadOnlyHelper.string(stmt, 0)
          let srcRaw = SQLiteReadOnlyHelper.string(stmt, 1)
          guard let src = AgentSource(rawValue: srcRaw) else { continue }
          let model = SQLiteReadOnlyHelper.string(stmt, 2)
          let inTok = Int(sqlite3_column_int64(stmt, 3))
          let cached = Int(sqlite3_column_int64(stmt, 4))
          let cWrite = Int(sqlite3_column_int64(stmt, 5))
          let outTok = Int(sqlite3_column_int64(stmt, 6))
          let reas = Int(sqlite3_column_int64(stmt, 7))
          let reqs = Int(sqlite3_column_int64(stmt, 8))
          let mOut = Int(sqlite3_column_int64(stmt, 9))
          let mSec = sqlite3_column_double(stmt, 10)
          let peak = sqlite3_column_double(stmt, 11)
          let cost = sqlite3_column_double(stmt, 12)
          let pSum = sqlite3_column_double(stmt, 13)
          let pCnt = Int(sqlite3_column_int64(stmt, 14))

          var bucket = byDay[day] ?? DayBucketSummary(day: day, inputTokens: 0, outputTokens: 0, requests: 0, measuredOutput: 0, measuredSeconds: 0, peakTPS: 0, costUSD: 0, rxBytes: 0, txBytes: 0)
          bucket.inputTokens += inTok
          bucket.outputTokens += outTok
          bucket.requests += reqs
          bucket.measuredOutput += mOut
          bucket.measuredSeconds += mSec
          bucket.peakTPS = max(bucket.peakTPS, peak)
          bucket.costUSD += cost
          byDay[day] = bucket

          var sStat = bySource[src] ?? DailySourceStats(day: day, source: src, inputTokens: 0, cachedInputTokens: 0, cacheWriteTokens: 0, outputTokens: 0, reasoningTokens: 0, requests: 0, measuredOutput: 0, measuredSeconds: 0, peakTPS: 0, costUSD: 0)
          sStat.inputTokens += inTok
          sStat.cachedInputTokens += cached
          sStat.cacheWriteTokens += cWrite
          sStat.outputTokens += outTok
          sStat.reasoningTokens += reas
          sStat.requests += reqs
          sStat.measuredOutput += mOut
          sStat.measuredSeconds += mSec
          sStat.peakTPS = max(sStat.peakTPS, peak)
          sStat.costUSD += cost
          bySource[src] = sStat

          let mKey = "\(src.rawValue):\(model)"
          var mStat = byModel[mKey] ?? ModelUsageSummary(source: src, model: model, outputTokens: 0, inputTokens: 0, requests: 0, measuredOutput: 0, measuredSeconds: 0, costUSD: 0, avgPerfScore: nil)
          mStat.outputTokens += outTok
          mStat.inputTokens += inTok
          mStat.requests += reqs
          mStat.measuredOutput += mOut
          mStat.measuredSeconds += mSec
          mStat.costUSD += cost
          byModel[mKey] = mStat
          if pCnt > 0 {
            var ps = modelPerfSums[mKey] ?? (0, 0)
            ps.0 += pSum
            ps.1 += pCnt
            modelPerfSums[mKey] = ps
          }
        }
        sqlite3_finalize(stmt)
      }

      var tStmt: OpaquePointer?
      if sqlite3_prepare_v2(db, "SELECT day, rx_bytes, tx_bytes FROM daily_traffic WHERE day >= ? AND day <= ?", -1, &tStmt, nil) == SQLITE_OK {
        sqlite3_bind_text(tStmt, 1, (startDay as NSString).utf8String, -1, nil)
        sqlite3_bind_text(tStmt, 2, (endDay as NSString).utf8String, -1, nil)
        while sqlite3_step(tStmt) == SQLITE_ROW {
          let day = SQLiteReadOnlyHelper.string(tStmt, 0)
          let rx = UInt64(max(0, sqlite3_column_int64(tStmt, 1)))
          let tx = UInt64(max(0, sqlite3_column_int64(tStmt, 2)))
          var bucket = byDay[day] ?? DayBucketSummary(day: day, inputTokens: 0, outputTokens: 0, requests: 0, measuredOutput: 0, measuredSeconds: 0, peakTPS: 0, costUSD: 0, rxBytes: 0, txBytes: 0)
          bucket.rxBytes += rx
          bucket.txBytes += tx
          byDay[day] = bucket
        }
        sqlite3_finalize(tStmt)
      }
    }

    for (k, ps) in modelPerfSums where ps.1 > 0 {
      byModel[k]?.avgPerfScore = ps.0 / Double(ps.1)
    }

    let sortedBuckets = byDay.values.sorted { $0.day < $1.day }
    let sortedModels = byModel.values.sorted { $0.costUSD == $1.costUSD ? $0.outputTokens > $1.outputTokens : $0.costUSD > $1.costUSD }
    let activeDays = sortedBuckets.filter { $0.requests > 0 || $0.outputTokens > 0 }.count

    return PeriodReportSummary(
      startDay: startDay,
      endDay: endDay,
      activeDays: activeDays,
      totalInputTokens: sortedBuckets.reduce(0) { $0 + $1.inputTokens },
      totalOutputTokens: sortedBuckets.reduce(0) { $0 + $1.outputTokens },
      totalRequests: sortedBuckets.reduce(0) { $0 + $1.requests },
      totalMeasuredOutput: sortedBuckets.reduce(0) { $0 + $1.measuredOutput },
      totalMeasuredSeconds: sortedBuckets.reduce(0.0) { $0 + $1.measuredSeconds },
      peakTPS: sortedBuckets.map(\.peakTPS).max() ?? 0,
      totalCostUSD: sortedBuckets.reduce(0.0) { $0 + $1.costUSD },
      totalRxBytes: sortedBuckets.reduce(0) { $0 + $1.rxBytes },
      totalTxBytes: sortedBuckets.reduce(0) { $0 + $1.txBytes },
      dailyBuckets: sortedBuckets,
      bySource: bySource,
      byModel: sortedModels
    )
  }

  func exportCSV(report: PeriodReportSummary) -> String {
    var lines = ["day,input_tokens,output_tokens,total_tokens,requests,avg_tps,peak_tps,cost_usd,rx_bytes,tx_bytes"]
    for b in report.dailyBuckets {
      lines.append(String(
        format: "%@,%d,%d,%d,%d,%.2f,%.2f,%.6f,%llu,%llu",
        b.day, b.inputTokens, b.outputTokens, b.totalTokens, b.requests,
        b.avgTPS, b.peakTPS, b.costUSD, b.rxBytes, b.txBytes
      ))
    }
    return lines.joined(separator: "\n") + "\n"
  }

  func clearAll() {
    lock.lock(); defer { lock.unlock() }
    exec("DELETE FROM daily_usage; DELETE FROM daily_traffic; DELETE FROM seen_responses;")
  }
}
