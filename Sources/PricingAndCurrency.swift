import Foundation

struct ModelPriceEntry: Identifiable, Sendable {
  let id: String
  let aliases: [String]
  let vendor: String
  let inputPerM: Double
  let outputPerM: Double
  let cacheReadPerM: Double
  let cacheWritePerM: Double
  let fastInputPerM: Double?
  let fastOutputPerM: Double?
  let ultrafastInputPerM: Double?
  let ultrafastOutputPerM: Double?

  init(
    id: String,
    aliases: [String] = [],
    vendor: String,
    inputPerM: Double,
    outputPerM: Double,
    cacheReadPerM: Double? = nil,
    cacheWritePerM: Double? = nil,
    fastInputPerM: Double? = nil,
    fastOutputPerM: Double? = nil,
    ultrafastInputPerM: Double? = nil,
    ultrafastOutputPerM: Double? = nil
  ) {
    self.id = id
    self.aliases = aliases
    self.vendor = vendor
    self.inputPerM = inputPerM
    self.outputPerM = outputPerM
    self.cacheReadPerM = cacheReadPerM ?? (inputPerM * 0.1)
    self.cacheWritePerM = cacheWritePerM ?? (inputPerM * 1.25)
    self.fastInputPerM = fastInputPerM
    self.fastOutputPerM = fastOutputPerM
    self.ultrafastInputPerM = ultrafastInputPerM
    self.ultrafastOutputPerM = ultrafastOutputPerM
  }
}

final class PricingCatalog: @unchecked Sendable {
  static let shared = PricingCatalog()
  let entries: [ModelPriceEntry]
  private let lookup: [String: ModelPriceEntry]
  let tableVersion: Int = 20

  init(entries: [ModelPriceEntry] = PricingCatalog.bundledEntries) {
    self.entries = entries
    var map: [String: ModelPriceEntry] = [:]
    for entry in entries {
      map[Self.normalize(entry.id)] = entry
      for alias in entry.aliases {
        map[Self.normalize(alias)] = entry
      }
    }
    self.lookup = map
  }

  static let bundledEntries: [ModelPriceEntry] = [
    // Anthropic (Claude) — incl. Opus 5.6 / Sonnet 5.6 (table v20)
    ModelPriceEntry(id: "claude-opus-5.6", aliases: ["claude-opus-5-6"], vendor: "anthropic", inputPerM: 4.0, outputPerM: 20.0, cacheReadPerM: 0.20, cacheWritePerM: 5.0, fastInputPerM: 8.0, fastOutputPerM: 40.0),
    ModelPriceEntry(id: "claude-sonnet-5.6", aliases: ["claude-sonnet-5-6"], vendor: "anthropic", inputPerM: 2.0, outputPerM: 10.0, cacheReadPerM: 0.10, cacheWritePerM: 2.50),
    ModelPriceEntry(id: "claude-opus-5.5", aliases: ["claude-opus-5-5"], vendor: "anthropic", inputPerM: 5.0, outputPerM: 25.0, cacheReadPerM: 0.50, cacheWritePerM: 6.25, fastInputPerM: 10.0, fastOutputPerM: 50.0),
    ModelPriceEntry(id: "claude-sonnet-5.5", aliases: ["claude-sonnet-5-5"], vendor: "anthropic", inputPerM: 3.0, outputPerM: 15.0, cacheReadPerM: 0.30, cacheWritePerM: 3.75),
    ModelPriceEntry(id: "claude-opus-4.5", aliases: ["claude-opus-4-5", "claude-opus-4.1", "claude-opus-4-1", "claude-opus-4"], vendor: "anthropic", inputPerM: 5.0, outputPerM: 25.0, cacheReadPerM: 0.50, cacheWritePerM: 6.25),
    ModelPriceEntry(id: "claude-sonnet-4.5", aliases: ["claude-sonnet-4-5", "claude-sonnet-4", "claude-3.7-sonnet", "claude-3-7-sonnet", "claude-3.5-sonnet", "claude-3-5-sonnet"], vendor: "anthropic", inputPerM: 3.0, outputPerM: 15.0, cacheReadPerM: 0.30, cacheWritePerM: 3.75),
    ModelPriceEntry(id: "claude-haiku-4.5", aliases: ["claude-haiku-4-5", "claude-3.5-haiku", "claude-3-5-haiku"], vendor: "anthropic", inputPerM: 1.0, outputPerM: 5.0, cacheReadPerM: 0.10, cacheWritePerM: 1.25),

    // OpenAI (GPT / o-series / Codex)
    ModelPriceEntry(id: "gpt-5.4", aliases: ["gpt-5.4-codex", "gpt-5.3-codex", "gpt-5.2-codex"], vendor: "openai", inputPerM: 2.5, outputPerM: 15.0, cacheReadPerM: 0.25, fastInputPerM: 5.0, fastOutputPerM: 30.0, ultrafastInputPerM: 10.0, ultrafastOutputPerM: 60.0),
    ModelPriceEntry(id: "gpt-5.1", aliases: ["gpt-5.1-codex", "gpt-5", "gpt-5-codex", "codex"], vendor: "openai", inputPerM: 1.25, outputPerM: 10.0, cacheReadPerM: 0.125, fastInputPerM: 2.5, fastOutputPerM: 20.0, ultrafastInputPerM: 5.0, ultrafastOutputPerM: 40.0),
    ModelPriceEntry(id: "gpt-5-mini", aliases: ["gpt-5.1-mini", "codex-mini"], vendor: "openai", inputPerM: 0.25, outputPerM: 2.0, cacheReadPerM: 0.025),
    ModelPriceEntry(id: "o3", aliases: ["o3-2025-04-16", "o3-pro"], vendor: "openai", inputPerM: 2.0, outputPerM: 8.0, cacheReadPerM: 0.50),
    ModelPriceEntry(id: "o4-mini", aliases: ["o4-mini-2025-04-16"], vendor: "openai", inputPerM: 1.10, outputPerM: 4.40, cacheReadPerM: 0.275),
    ModelPriceEntry(id: "gpt-4.1", aliases: ["gpt-4o"], vendor: "openai", inputPerM: 2.0, outputPerM: 8.0, cacheReadPerM: 0.50),
    ModelPriceEntry(id: "gpt-4.1-mini", aliases: ["gpt-4o-mini"], vendor: "openai", inputPerM: 0.40, outputPerM: 1.60, cacheReadPerM: 0.10),

    // Google (Gemini)
    ModelPriceEntry(id: "gemini-4-neon", aliases: ["gemini-neon"], vendor: "google", inputPerM: 2.0, outputPerM: 12.0, cacheReadPerM: 0.20, cacheWritePerM: 2.50),
    ModelPriceEntry(id: "gemini-4-carbon", aliases: ["gemini-carbon"], vendor: "google", inputPerM: 1.25, outputPerM: 10.0, cacheReadPerM: 0.125, cacheWritePerM: 1.5625),
    ModelPriceEntry(id: "gemini-4-hydrogen", aliases: ["gemini-hydrogen"], vendor: "google", inputPerM: 0.50, outputPerM: 3.0, cacheReadPerM: 0.05, cacheWritePerM: 0.625),
    ModelPriceEntry(id: "gemini-4-helium", aliases: ["gemini-helium"], vendor: "google", inputPerM: 0.20, outputPerM: 1.20, cacheReadPerM: 0.02, cacheWritePerM: 0.25),
    ModelPriceEntry(id: "gemini-3-pro", aliases: ["gemini-3.0-pro", "gemini-2.5-pro"], vendor: "google", inputPerM: 1.25, outputPerM: 10.0, cacheReadPerM: 0.125),
    ModelPriceEntry(id: "gemini-3-flash", aliases: ["gemini-3.0-flash", "gemini-2.5-flash"], vendor: "google", inputPerM: 0.30, outputPerM: 2.50, cacheReadPerM: 0.03),

    // DeepSeek
    ModelPriceEntry(id: "deepseek-r1", aliases: ["deepseek-reasoner"], vendor: "deepseek", inputPerM: 0.55, outputPerM: 2.19, cacheReadPerM: 0.14),
    ModelPriceEntry(id: "deepseek-v3", aliases: ["deepseek-chat", "deepseek-v3.2", "deepseek-v3.1", "dsh"], vendor: "deepseek", inputPerM: 0.27, outputPerM: 1.10, cacheReadPerM: 0.07),

    // MiniMax
    ModelPriceEntry(id: "minimax-m4", aliases: ["MiniMax-M4"], vendor: "minimax", inputPerM: 0.60, outputPerM: 2.40, cacheReadPerM: 0.06),
    ModelPriceEntry(id: "minimax-m4-highspeed", aliases: ["MiniMax-M4-Highspeed"], vendor: "minimax", inputPerM: 1.20, outputPerM: 4.80, cacheReadPerM: 0.12),
    ModelPriceEntry(id: "minimax-m3", aliases: ["MiniMax-M3", "minimax-m2.5", "minimax-m2"], vendor: "minimax", inputPerM: 0.30, outputPerM: 1.20, cacheReadPerM: 0.03),

    // Qwen
    ModelPriceEntry(id: "qwen4-max", aliases: ["qwen-4-max", "qwen4-max-latest"], vendor: "qwen", inputPerM: 1.60, outputPerM: 6.40, cacheReadPerM: 0.16),
    ModelPriceEntry(id: "qwen3-coder-plus", aliases: ["qwen3-coder", "qwen3-max", "qwen-max"], vendor: "qwen", inputPerM: 1.00, outputPerM: 5.00, cacheReadPerM: 0.10),
    ModelPriceEntry(id: "qwen3-plus", aliases: ["qwen-plus", "qwen-turbo"], vendor: "qwen", inputPerM: 0.40, outputPerM: 1.20, cacheReadPerM: 0.04),

    // GLM (Zhipu)
    ModelPriceEntry(id: "glm-5.4", aliases: ["glm-5", "glm-4.6", "glm-4.5"], vendor: "zhipu", inputPerM: 0.60, outputPerM: 2.20, cacheReadPerM: 0.11),

    // Kimi (Moonshot)
    ModelPriceEntry(id: "kimi-k2.5", aliases: ["kimi-k2", "moonshot-v1"], vendor: "moonshot", inputPerM: 0.60, outputPerM: 2.50, cacheReadPerM: 0.15),

    // Grok (xAI)
    ModelPriceEntry(id: "grok-4.7-build", aliases: ["grok-4", "grok-3", "grok-code-fast"], vendor: "xai", inputPerM: 3.0, outputPerM: 15.0, cacheReadPerM: 0.75),

    // Meta / Mistral
    ModelPriceEntry(id: "llama-4-maverick", aliases: ["llama-4", "llama-3.3"], vendor: "meta", inputPerM: 0.25, outputPerM: 0.80, cacheReadPerM: 0.05),
    ModelPriceEntry(id: "mistral-large", aliases: ["devstral", "codestral"], vendor: "mistral", inputPerM: 2.0, outputPerM: 6.0, cacheReadPerM: 0.20),
  ]

  static func normalize(_ raw: String) -> String {
    var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    // Strip provider prefixes like "anthropic/", "openai.", "global.anthropic."
    if let slash = s.lastIndex(of: "/") {
      s = String(s[s.index(after: slash)...])
    }
    for prefix in ["global.anthropic.", "us.anthropic.", "eu.anthropic.", "anthropic.", "openai.", "google."] {
      if s.hasPrefix(prefix) { s = String(s.dropFirst(prefix.count)) }
    }
    // Strip bracket / @ / parenthetical display modifiers (e.g., "(High)") and speed suffixes
    if let bracket = s.firstIndex(of: "[") { s = String(s[..<bracket]) }
    if let at = s.firstIndex(of: "@") { s = String(s[..<at]) }
    if let paren = s.range(of: #"\s*\([^)]*\)$"#, options: .regularExpression) {
      s.removeSubrange(paren)
    }
    s = s.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: " ", with: "-")
    for suffix in ["-ultrafast", "-ultraspeed", "-fast", "-latest", ":latest", "-preview"] {
      if s.hasSuffix(suffix) { s = String(s.dropLast(suffix.count)) }
    }
    // Strip trailing YYYY-MM-DD or YYYYMMDD date stamp
    if let range = s.range(of: #"-20\d{2}-?\d{2}-?\d{2}$"#, options: .regularExpression) {
      s.removeSubrange(range)
    }
    return s
  }

  static func tierHint(fromRawModel raw: String?) -> ExecutionTier? {
    guard let raw = raw?.lowercased() else { return nil }
    if raw.contains("-ultrafast") || raw.contains("-ultraspeed") { return .ultrafast }
    if raw.contains("-fast") { return .fast }
    return nil
  }

  func resolve(model rawModel: String?) -> ModelPriceEntry? {
    guard let rawModel, !rawModel.isEmpty else { return nil }
    let norm = Self.normalize(rawModel)
    if let exact = lookup[norm] { return exact }
    // Prefix / substring heuristic fallback for versioned IDs
    let keys = lookup.keys.sorted { $0.count > $1.count }
    for key in keys where norm.hasPrefix(key) || norm.contains(key) {
      return lookup[key]
    }
    return nil
  }

  func vendor(for rawModel: String?, fallbackSource: AgentSource) -> String {
    if let entry = resolve(model: rawModel) { return entry.vendor }
    if let m = rawModel?.lowercased() {
      if m.contains("claude") || m.contains("opus") || m.contains("sonnet") || m.contains("haiku") { return "anthropic" }
      if m.contains("gpt") || m.contains("codex") || m.hasPrefix("o1") || m.hasPrefix("o3") || m.hasPrefix("o4") { return "openai" }
      if m.contains("gemini") { return "google" }
      if m.contains("deepseek") { return "deepseek" }
      if m.contains("minimax") { return "minimax" }
      if m.contains("qwen") { return "qwen" }
      if m.contains("glm") { return "zhipu" }
      if m.contains("kimi") || m.contains("moonshot") { return "moonshot" }
      if m.contains("grok") { return "xai" }
      if m.contains("llama") { return "meta" }
      if m.contains("mistral") || m.contains("codestral") || m.contains("devstral") { return "mistral" }
      if m.contains("hunyuan") { return "hunyuan" }
    }
    return fallbackSource.defaultVendor
  }

  func costUSD(for response: NormalizedResponse) -> Double? {
    guard let entry = resolve(model: response.model) else { return nil }
    let tier = response.executionTier == .unknown ? (Self.tierHint(fromRawModel: response.model) ?? .standard) : response.executionTier
    let inRate: Double
    let outRate: Double
    switch tier {
    case .ultrafast:
      inRate = entry.ultrafastInputPerM ?? entry.fastInputPerM ?? entry.inputPerM
      outRate = entry.ultrafastOutputPerM ?? entry.fastOutputPerM ?? entry.outputPerM
    case .fast:
      inRate = entry.fastInputPerM ?? entry.inputPerM
      outRate = entry.fastOutputPerM ?? entry.outputPerM
    case .flex:
      inRate = entry.inputPerM * 0.5
      outRate = entry.outputPerM * 0.5
    default:
      inRate = entry.inputPerM
      outRate = entry.outputPerM
    }
    let cached = min(max(0, response.cachedInputTokens), max(0, response.inputTokens))
    let cacheWrite = min(max(0, response.cacheWriteTokens), max(0, response.inputTokens - cached))
    let uncached = max(0, response.inputTokens - cached - cacheWrite)
    let out = max(0, response.outputTokens)
    let total =
      Double(uncached) * inRate +
      Double(cached) * entry.cacheReadPerM +
      Double(cacheWrite) * entry.cacheWritePerM +
      Double(out) * outRate
    return total / 1_000_000.0
  }
}

struct CurrencyInfo: Identifiable, Sendable {
  let code: String
  let symbol: String
  let name: String
  let decimals: Int
  let defaultRateFromUSD: Double
  var id: String { code }
}

final class CurrencyCatalog: ObservableObject, @unchecked Sendable {
  static let shared = CurrencyCatalog()

  static let supported: [CurrencyInfo] = [
    CurrencyInfo(code: "USD", symbol: "$", name: "美元", decimals: 2, defaultRateFromUSD: 1.0),
    CurrencyInfo(code: "CNY", symbol: "¥", name: "人民币", decimals: 2, defaultRateFromUSD: 7.25),
    CurrencyInfo(code: "TWD", symbol: "NT$", name: "新台币", decimals: 1, defaultRateFromUSD: 32.1),
    CurrencyInfo(code: "HKD", symbol: "HK$", name: "港币", decimals: 2, defaultRateFromUSD: 7.78),
    CurrencyInfo(code: "JPY", symbol: "¥", name: "日元", decimals: 0, defaultRateFromUSD: 152.0),
    CurrencyInfo(code: "EUR", symbol: "€", name: "欧元", decimals: 2, defaultRateFromUSD: 0.92),
    CurrencyInfo(code: "GBP", symbol: "£", name: "英镑", decimals: 2, defaultRateFromUSD: 0.79),
    CurrencyInfo(code: "KRW", symbol: "₩", name: "韩元", decimals: 0, defaultRateFromUSD: 1380.0),
    CurrencyInfo(code: "SGD", symbol: "S$", name: "新加坡元", decimals: 2, defaultRateFromUSD: 1.34),
    CurrencyInfo(code: "AUD", symbol: "A$", name: "澳元", decimals: 2, defaultRateFromUSD: 1.52),
    CurrencyInfo(code: "CAD", symbol: "C$", name: "加元", decimals: 2, defaultRateFromUSD: 1.39),
    CurrencyInfo(code: "CHF", symbol: "CHF ", name: "瑞士法郎", decimals: 2, defaultRateFromUSD: 0.88),
    CurrencyInfo(code: "INR", symbol: "₹", name: "印度卢比", decimals: 2, defaultRateFromUSD: 84.5),
    CurrencyInfo(code: "BRL", symbol: "R$", name: "巴西雷亚尔", decimals: 2, defaultRateFromUSD: 5.75),
    CurrencyInfo(code: "MXN", symbol: "MX$", name: "墨西哥比索", decimals: 2, defaultRateFromUSD: 20.1),
    CurrencyInfo(code: "RUB", symbol: "₽", name: "俄罗斯卢布", decimals: 2, defaultRateFromUSD: 96.0),
    CurrencyInfo(code: "SEK", symbol: "kr ", name: "瑞典克朗", decimals: 2, defaultRateFromUSD: 10.6),
    CurrencyInfo(code: "NOK", symbol: "kr ", name: "挪威克朗", decimals: 2, defaultRateFromUSD: 10.9),
    CurrencyInfo(code: "DKK", symbol: "kr ", name: "丹麦克朗", decimals: 2, defaultRateFromUSD: 6.88),
    CurrencyInfo(code: "PLN", symbol: "zł", name: "波兰兹罗提", decimals: 2, defaultRateFromUSD: 4.02),
    CurrencyInfo(code: "CZK", symbol: "Kč", name: "捷克克朗", decimals: 1, defaultRateFromUSD: 23.4),
    CurrencyInfo(code: "HUF", symbol: "Ft", name: "匈牙利福林", decimals: 0, defaultRateFromUSD: 374.0),
    CurrencyInfo(code: "TRY", symbol: "₺", name: "土耳其里拉", decimals: 2, defaultRateFromUSD: 34.3),
    CurrencyInfo(code: "ZAR", symbol: "R ", name: "南非兰特", decimals: 2, defaultRateFromUSD: 17.8),
    CurrencyInfo(code: "NZD", symbol: "NZ$", name: "新西兰元", decimals: 2, defaultRateFromUSD: 1.66),
    CurrencyInfo(code: "THB", symbol: "฿", name: "泰铢", decimals: 2, defaultRateFromUSD: 34.0),
    CurrencyInfo(code: "MYR", symbol: "RM", name: "马来西亚林吉特", decimals: 2, defaultRateFromUSD: 4.42),
    CurrencyInfo(code: "IDR", symbol: "Rp", name: "印尼盾", decimals: 0, defaultRateFromUSD: 15800.0),
    CurrencyInfo(code: "PHP", symbol: "₱", name: "菲律宾比索", decimals: 2, defaultRateFromUSD: 58.2),
    CurrencyInfo(code: "VND", symbol: "₫", name: "越南盾", decimals: 0, defaultRateFromUSD: 25300.0),
    CurrencyInfo(code: "AED", symbol: "AED ", name: "阿联酋迪拉姆", decimals: 2, defaultRateFromUSD: 3.67),
    CurrencyInfo(code: "SAR", symbol: "SAR ", name: "沙特里亚尔", decimals: 2, defaultRateFromUSD: 3.75),
    CurrencyInfo(code: "ILS", symbol: "₪", name: "以色列新谢克尔", decimals: 2, defaultRateFromUSD: 3.72),
    CurrencyInfo(code: "ARS", symbol: "ARS ", name: "阿根廷比索", decimals: 2, defaultRateFromUSD: 990.0),
    CurrencyInfo(code: "CLP", symbol: "CLP$", name: "智利比索", decimals: 0, defaultRateFromUSD: 955.0),
    CurrencyInfo(code: "COP", symbol: "COP$", name: "哥伦比亚比索", decimals: 0, defaultRateFromUSD: 4320.0),
    CurrencyInfo(code: "PEN", symbol: "S/", name: "秘鲁索尔", decimals: 2, defaultRateFromUSD: 3.76),
    CurrencyInfo(code: "UAH", symbol: "₴", name: "乌克兰格里夫纳", decimals: 2, defaultRateFromUSD: 41.3),
  ]

  @Published private(set) var rates: [String: Double]
  @Published private(set) var lastUpdated: Date?
  private var etag: String?
  private let lock = NSLock()

  init() {
    var dict: [String: Double] = [:]
    for c in Self.supported { dict[c.code] = c.defaultRateFromUSD }
    if let saved = UserDefaults.standard.dictionary(forKey: "fxRates") as? [String: Double] {
      for (k, v) in saved where v.isFinite && v > 0 { dict[k] = v }
    }
    self.rates = dict
    if let ts = UserDefaults.standard.object(forKey: "fxLastUpdated") as? Double {
      self.lastUpdated = Date(timeIntervalSince1970: ts)
    }
    self.etag = UserDefaults.standard.string(forKey: "fxETag")
  }

  func info(code: String) -> CurrencyInfo {
    Self.supported.first { $0.code == code } ?? Self.supported[0]
  }

  func rate(code: String) -> Double {
    lock.lock(); defer { lock.unlock() }
    return rates[code] ?? info(code: code).defaultRateFromUSD
  }

  func format(usd: Double, code: String, perSecond: Bool = false) -> String {
    let cur = info(code: code)
    let value = usd * rate(code: code)
    let suffix = perSecond ? "/s" : ""
    if abs(value) == 0 {
      return "\(cur.symbol)0.\(String(repeating: "0", count: max(0, cur.decimals)))\(suffix)"
    }
    if perSecond && abs(value) < 0.01 {
      return String(format: "%@%.4f%@", cur.symbol, value, suffix)
    }
    let digits = abs(value) < 0.01 && cur.decimals >= 2 ? 4 : cur.decimals
    return String(format: "%@%.\(digits)f%@", cur.symbol, value, suffix)
  }

  func syncIfNeeded(networkEnabled: Bool, selectedCode: String, force: Bool = false) {
    guard networkEnabled, (selectedCode != "USD" || force) else { return }
    if !force, let last = lastUpdated, Date().timeIntervalSince(last) < 86400 { return }
    guard let url = URL(string: "https://open.er-api.com/v6/latest/USD") else { return }
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    if let etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
    URLSession.shared.dataTask(with: request) { [weak self] data, response, _ in
      guard let self, let http = response as? HTTPURLResponse else { return }
      if http.statusCode == 304 {
        DispatchQueue.main.async {
          self.lastUpdated = Date()
          UserDefaults.standard.set(self.lastUpdated!.timeIntervalSince1970, forKey: "fxLastUpdated")
        }
        return
      }
      guard (200...299).contains(http.statusCode),
            let data, data.count <= 256 * 1024,
            let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let rawRates = obj["rates"] as? [String: Any] else { return }
      var updated = self.rates
      for c in Self.supported {
        if let n = (rawRates[c.code] as? NSNumber)?.doubleValue, n.isFinite, n > 0 {
          updated[c.code] = n
        }
      }
      let newETag = http.value(forHTTPHeaderField: "ETag")
      DispatchQueue.main.async {
        self.lock.lock()
        self.rates = updated
        self.lock.unlock()
        self.lastUpdated = Date()
        self.etag = newETag
        UserDefaults.standard.set(updated, forKey: "fxRates")
        UserDefaults.standard.set(self.lastUpdated!.timeIntervalSince1970, forKey: "fxLastUpdated")
        if let newETag { UserDefaults.standard.set(newETag, forKey: "fxETag") }
      }
    }.resume()
  }
}
