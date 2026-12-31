import AppKit
import CryptoKit
import Foundation
import SwiftUI

enum CharacterPackConstants {
  static let catalogURL = URL(string: "https://github.com/zoefix/agent-speed/releases/download/characters/catalog.json")!
  static let allowedHosts: Set<String> = [
    "github.com",
    "objects.githubusercontent.com",
    "release-assets.githubusercontent.com"
  ]
  static let catalogFormat = "agent-speed-character-catalog"
  static let packFormat = "agent-speed-character-pack"
  static let supportedVersion = 1

  static func isAllowedURL(_ url: URL) -> Bool {
    guard url.scheme?.lowercased() == "https",
          let host = url.host?.lowercased() else { return false }
    return allowedHosts.contains(host)
  }

  static func isSafeRelativePath(_ path: String) -> Bool {
    guard !path.isEmpty,
          !path.hasPrefix("/"),
          !path.hasPrefix("\\"),
          !path.contains("\\"),
          !path.contains("\0") else { return false }
    let components = path.split(separator: "/", omittingEmptySubsequences: false)
    if components.contains(where: { $0 == ".." || $0 == "." || $0.isEmpty }) {
      return false
    }
    return true
  }

  static func isSafeID(_ id: String) -> Bool {
    guard !id.isEmpty, id.count <= 48 else { return false }
    return id.allSatisfy { ch in
      (ch >= "a" && ch <= "z") || (ch >= "0" && ch <= "9") || ch == "-"
    }
  }

  static func storageDirectory() -> URL {
    if let env = ProcessInfo.processInfo.environment["AGENT_SIGNAL_CHARACTERS"]
      ?? ProcessInfo.processInfo.environment["AGENT_SPEED_CHARACTERS"],
       !env.isEmpty {
      return URL(fileURLWithPath: env, isDirectory: true)
    }
    let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
    return appSupport
      .appendingPathComponent("AgentSignal", isDirectory: true)
      .appendingPathComponent("Characters", isDirectory: true)
  }

  static func vendor(forModelFamily model: String) -> String? {
    let tail = model.split(separator: "/").last.map(String.init)?.lowercased() ?? model.lowercased()
    if tail.hasPrefix("doubao") || tail.hasPrefix("seed-") || tail.hasPrefix("ui-tars") { return "bytedance" }
    if tail.hasPrefix("llama") { return "meta" }
    if tail.hasPrefix("sonar") || tail.hasPrefix("pplx") || tail.hasPrefix("r1-1776") { return "perplexity" }
    if tail.hasPrefix("ernie") { return "baidu" }
    if tail.hasPrefix("hunyuan") { return "tencent" }
    if tail.hasPrefix("rwkv") { return "rwkv" }
    return nil
  }

  static func formatBytes(_ bytes: Int64) -> String {
    let mb = Double(bytes) / 1_000_000.0
    if mb >= 1 { return String(format: "%.1f MB", mb) }
    let kb = Double(bytes) / 1_000.0
    return String(format: "%.0f KB", max(1, kb))
  }
}

struct CharacterArtistCredit: Codable, Equatable, Sendable {
  let name: String
  let url: String?
}

struct CharacterCatalogEntry: Codable, Identifiable, Equatable, Sendable {
  let id: String
  let packVersion: Int
  let name: [String: String]
  let vendors: [String]
  let accent: String
  let artist: CharacterArtistCredit?
  let size: Int64
  let sha256: String
  let url: String
  let preview: String?

  var displayName: String {
    name["zh-Hans"] ?? name["zh-Hant"] ?? name["en"] ?? name["ja"] ?? id
  }

  var accentColor: Color { Color(hex: accent) }
}

struct CharacterCatalog: Codable, Equatable, Sendable {
  let format: String
  let version: Int
  let characters: [CharacterCatalogEntry]
}

struct CharacterManifest: Codable, Equatable, Sendable {
  let format: String
  let version: Int
  let id: String
  let packVersion: Int
  let name: [String: String]
  let vendors: [String]
  let accent: String
  let artist: CharacterArtistCredit?
  let license: String?
  let minApp: String?
  let poses: [String: String]
  let states: [String: String]?
  let preview: String

  var displayName: String {
    name["zh-Hans"] ?? name["zh-Hant"] ?? name["en"] ?? name["ja"] ?? id
  }

  var accentColor: Color { Color(hex: accent) }

  static func validate(_ manifest: CharacterManifest, expectedID: String? = nil, rootURL: URL? = nil) throws {
    guard manifest.format == CharacterPackConstants.packFormat else {
      throw CharacterPackError.invalidManifest("格式不匹配: \(manifest.format)")
    }
    guard manifest.version == CharacterPackConstants.supportedVersion else {
      throw CharacterPackError.invalidManifest("不支持的格式版本: \(manifest.version)")
    }
    guard CharacterPackConstants.isSafeID(manifest.id) else {
      throw CharacterPackError.invalidManifest("非法角色 ID: \(manifest.id)")
    }
    if let expected = expectedID, manifest.id != expected {
      throw CharacterPackError.invalidManifest("角色 ID 不一致: \(manifest.id) ≠ \(expected)")
    }
    guard let idlePath = manifest.poses["idle"], !idlePath.isEmpty else {
      throw CharacterPackError.invalidManifest("缺少必需的 idle 姿势")
    }
    var pathsToCheck = [manifest.preview] + Array(manifest.poses.values)
    if let states = manifest.states {
      pathsToCheck.append(contentsOf: states.values)
    }
    for rel in pathsToCheck {
      guard CharacterPackConstants.isSafeRelativePath(rel) else {
        throw CharacterPackError.invalidManifest("检测到不安全路径: \(rel)")
      }
      if let root = rootURL {
        let resolved = root.appendingPathComponent(rel).resolvingSymlinksInPath()
        let base = root.resolvingSymlinksInPath()
        guard resolved.path.hasPrefix(base.path + "/") || resolved.path == base.path else {
          throw CharacterPackError.invalidManifest("路径越界: \(rel)")
        }
      }
    }
    if let root = rootURL {
      let rigURL = root.appendingPathComponent(idlePath).appendingPathComponent("rig.json")
      let atlasURL = root.appendingPathComponent(idlePath).appendingPathComponent("atlas.png")
      guard FileManager.default.fileExists(atPath: rigURL.path),
            FileManager.default.fileExists(atPath: atlasURL.path) else {
        throw CharacterPackError.invalidManifest("idle 姿势缺少 rig.json 或 atlas.png")
      }
    }
  }
}

enum CharacterPackError: LocalizedError {
  case networkDisabled
  case disallowedURL(String)
  case invalidCatalog(String)
  case invalidManifest(String)
  case sizeMismatch(expected: Int64, actual: Int64)
  case checksumMismatch
  case unzipFailed(String)
  case httpStatus(Int)

  var errorDescription: String? {
    switch self {
    case .networkDisabled: return "已关闭联网功能"
    case .disallowedURL(let u): return "不支持的下载来源：\(u)"
    case .invalidCatalog(let r): return "角色目录无效：\(r)"
    case .invalidManifest(let r): return "角色包校验失败：\(r)"
    case .sizeMismatch(let e, let a): return "文件大小不匹配（期望 \(e)，实际 \(a)）"
    case .checksumMismatch: return "SHA-256 校验失败，已舍弃"
    case .unzipFailed(let r): return "解压失败：\(r)"
    case .httpStatus(let code): return "服务器返回 HTTP \(code)"
    }
  }
}

enum CharacterDownloadState: Equatable {
  case idle
  case queued
  case downloading(Double)
  case verifying
  case installing
  case installed
  case updateAvailable
  case failed(String)
}

struct InstalledCharacterPack: Identifiable, Equatable {
  let manifest: CharacterManifest
  let folderURL: URL

  var id: String { manifest.id }
  var previewURL: URL { folderURL.appendingPathComponent(manifest.preview) }

  func poseURL(forBand band: String) -> URL? {
    let fallbackOrder = ["idle", "cruise", "boost", "overdrive", "redline"]
    if let rel = manifest.poses[band] {
      return folderURL.appendingPathComponent(rel)
    }
    if let idx = fallbackOrder.firstIndex(of: band) {
      for i in stride(from: idx - 1, through: 0, by: -1) {
        if let rel = manifest.poses[fallbackOrder[i]] {
          return folderURL.appendingPathComponent(rel)
        }
      }
    }
    return manifest.poses["idle"].map { folderURL.appendingPathComponent($0) }
  }

  func statePoseURL(forState state: String) -> URL? {
    guard let rel = manifest.states?[state] else { return nil }
    return folderURL.appendingPathComponent(rel)
  }
}

private final class AllowlistRedirectDelegate: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    if let url = request.url, CharacterPackConstants.isAllowedURL(url) {
      completionHandler(request)
    } else {
      completionHandler(nil)
    }
  }
}

private final class PackDownloadDelegate: NSObject, URLSessionDownloadDelegate, URLSessionTaskDelegate {
  let onProgress: (Double) -> Void
  var continuation: CheckedContinuation<(URL, URLResponse), Error>?
  private var downloadedTempURL: URL?
  private var finalResponse: URLResponse?

  init(onProgress: @escaping (Double) -> Void) {
    self.onProgress = onProgress
  }

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    if let url = request.url, CharacterPackConstants.isAllowedURL(url) {
      completionHandler(request)
    } else {
      completionHandler(nil)
    }
  }

  func urlSession(
    _ session: URLSession,
    downloadTask: URLSessionDownloadTask,
    didWriteData bytesWritten: Int64,
    totalBytesWritten: Int64,
    totalBytesExpectedToWrite: Int64
  ) {
    guard totalBytesExpectedToWrite > 0 else { return }
    let frac = min(1.0, max(0.0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
    onProgress(frac)
  }

  func urlSession(
    _ session: URLSession,
    downloadTask: URLSessionDownloadTask,
    didFinishDownloadingTo location: URL
  ) {
    let fm = FileManager.default
    let safeTemp = fm.temporaryDirectory.appendingPathComponent("agentsignal-char-\(UUID().uuidString).zip")
    do {
      try fm.copyItem(at: location, to: safeTemp)
      downloadedTempURL = safeTemp
      finalResponse = downloadTask.response
    } catch {
      continuation?.resume(throwing: error)
      continuation = nil
    }
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    guard let cont = continuation else { return }
    continuation = nil
    if let error = error {
      if let temp = downloadedTempURL { try? FileManager.default.removeItem(at: temp) }
      cont.resume(throwing: error)
      return
    }
    guard let temp = downloadedTempURL, let resp = finalResponse ?? task.response else {
      cont.resume(throwing: CharacterPackError.unzipFailed("下载临时文件丢失"))
      return
    }
    cont.resume(returning: (temp, resp))
  }
}

@MainActor final class CharacterPackStore: ObservableObject {
  static let shared = CharacterPackStore()

  @Published private(set) var catalog: [CharacterCatalogEntry] = []
  @Published private(set) var installedPacks: [String: InstalledCharacterPack] = [:]
  @Published private(set) var downloadStates: [String: CharacterDownloadState] = [:]
  @Published private(set) var previewImages: [String: NSImage] = [:]
  @Published private(set) var isFetchingCatalog: Bool = false
  @Published private(set) var catalogError: String? = nil
  @Published private(set) var autoStatus: String? = nil
  @Published var setAsideIDs: Set<String> {
    didSet {
      UserDefaults.standard.set(Array(setAsideIDs), forKey: "hub.charactersSetAside")
    }
  }

  private let rootURL: URL
  private let previewCacheURL: URL
  private let catalogCacheURL: URL
  private var activeDownloads: [String: Task<Void, Never>] = [:]
  private var activeURLTasks: [String: URLSessionDownloadTask] = [:]
  private var autoDownloadTask: Task<Void, Never>? = nil
  private var lastCatalogFetch: Date? = nil
  private let redirectDelegate = AllowlistRedirectDelegate()
  private var session: URLSession!

  init(rootURL: URL? = nil) {
    let base = rootURL ?? CharacterPackConstants.storageDirectory()
    self.rootURL = base
    self.previewCacheURL = base.appendingPathComponent(".previews", isDirectory: true)
    self.catalogCacheURL = base.appendingPathComponent("catalog.json")
    if let saved = UserDefaults.standard.array(forKey: "hub.charactersSetAside") as? [String] {
      self.setAsideIDs = Set(saved)
    } else {
      self.setAsideIDs = []
    }
    let config = URLSessionConfiguration.default
    config.timeoutIntervalForRequest = 60
    config.timeoutIntervalForResource = 600
    config.waitsForConnectivity = true
    self.session = URLSession(configuration: config, delegate: redirectDelegate, delegateQueue: nil)
    loadCachedCatalog()
    scanInstalledPacks()
  }

  var storagePath: String { rootURL.path }

  var isAutoDownloading: Bool { autoDownloadTask != nil }

  var installedList: [InstalledCharacterPack] {
    let order = catalog.map(\.id)
    return installedPacks.values.sorted { a, b in
      let ia = order.firstIndex(of: a.id) ?? Int.max
      let ib = order.firstIndex(of: b.id) ?? Int.max
      if ia != ib { return ia < ib }
      return a.id < b.id
    }
  }

  func displayName(for id: String) -> String {
    installedPacks[id]?.manifest.displayName
      ?? catalog.first(where: { $0.id == id })?.displayName
      ?? id
  }

  func installedPack(forVendor vendor: String) -> InstalledCharacterPack? {
    let key = vendor.lowercased()
    for entry in catalog {
      if entry.vendors.contains(key), let pack = installedPacks[entry.id] {
        return pack
      }
    }
    return installedPacks.values.first { $0.manifest.vendors.contains(key) }
  }

  func catalogEntry(forVendor vendor: String) -> CharacterCatalogEntry? {
    let key = vendor.lowercased()
    return catalog.first { $0.vendors.contains(key) }
  }

  func state(for id: String) -> CharacterDownloadState {
    if let st = downloadStates[id] { return st }
    if let installed = installedPacks[id] {
      if let entry = catalog.first(where: { $0.id == id }),
         entry.packVersion > installed.manifest.packVersion {
        return .updateAvailable
      }
      return .installed
    }
    return .idle
  }

  private func loadCachedCatalog() {
    guard let data = try? Data(contentsOf: catalogCacheURL),
          let parsed = try? JSONDecoder().decode(CharacterCatalog.self, from: data),
          parsed.format == CharacterPackConstants.catalogFormat,
          parsed.version == CharacterPackConstants.supportedVersion else { return }
    catalog = parsed.characters
  }

  nonisolated static func loadThumbnail(from url: URL, maxPixelSize: Int = 220) -> NSImage? {
    autoreleasepool {
      guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
      let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceShouldCacheImmediately: false
      ]
      guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
        return nil
      }
      return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
  }

  func scanInstalledPacks() {
    let fm = FileManager.default
    guard let items = try? fm.contentsOfDirectory(
      at: rootURL,
      includingPropertiesForKeys: [.isDirectoryKey],
      options: [.skipsHiddenFiles]
    ) else {
      installedPacks = [:]
      return
    }
    var found: [String: InstalledCharacterPack] = [:]
    for dir in items {
      guard CharacterPackConstants.isSafeID(dir.lastPathComponent) else { continue }
      let manifestURL = dir.appendingPathComponent("manifest.json")
      guard let data = try? Data(contentsOf: manifestURL),
            let manifest = try? JSONDecoder().decode(CharacterManifest.self, from: data),
            (try? CharacterManifest.validate(manifest, expectedID: dir.lastPathComponent, rootURL: dir)) != nil else {
        continue
      }
      let pack = InstalledCharacterPack(manifest: manifest, folderURL: dir)
      found[manifest.id] = pack
      if previewImages[manifest.id] == nil, let img = Self.loadThumbnail(from: pack.previewURL) {
        previewImages[manifest.id] = img
      }
    }
    installedPacks = found
    for (id, _) in found {
      if case .installed = downloadStates[id] { continue }
      if activeDownloads[id] == nil {
        if let entry = catalog.first(where: { $0.id == id }),
           entry.packVersion > (found[id]?.manifest.packVersion ?? 0) {
          downloadStates[id] = .updateAvailable
        } else {
          downloadStates[id] = .installed
        }
      }
    }
  }

  func refreshCatalog(force: Bool = false, networkEnabled: Bool) async {
    guard networkEnabled else {
      catalogError = CharacterPackError.networkDisabled.localizedDescription
      return
    }
    if !force, let last = lastCatalogFetch, Date().timeIntervalSince(last) < 86_400, !catalog.isEmpty {
      return
    }
    isFetchingCatalog = true
    catalogError = nil
    defer { isFetchingCatalog = false }
    do {
      guard CharacterPackConstants.isAllowedURL(CharacterPackConstants.catalogURL) else {
        throw CharacterPackError.disallowedURL(CharacterPackConstants.catalogURL.absoluteString)
      }
      let (data, response) = try await session.data(from: CharacterPackConstants.catalogURL)
      if let http = response as? HTTPURLResponse, http.statusCode != 200 {
        throw CharacterPackError.httpStatus(http.statusCode)
      }
      let parsed = try JSONDecoder().decode(CharacterCatalog.self, from: data)
      guard parsed.format == CharacterPackConstants.catalogFormat,
            parsed.version == CharacterPackConstants.supportedVersion else {
        throw CharacterPackError.invalidCatalog("格式或版本不受支持")
      }
      let fm = FileManager.default
      try? fm.createDirectory(at: rootURL, withIntermediateDirectories: true)
      try? data.write(to: catalogCacheURL, options: .atomic)
      catalog = parsed.characters
      lastCatalogFetch = Date()
      scanInstalledPacks()
    } catch {
      catalogError = error.localizedDescription
    }
  }

  func loadPreviewIfNeeded(for entry: CharacterCatalogEntry, networkEnabled: Bool) {
    if previewImages[entry.id] != nil { return }
    if let installed = installedPacks[entry.id], let img = Self.loadThumbnail(from: installed.previewURL) {
      previewImages[entry.id] = img
      return
    }
    let cached = previewCacheURL.appendingPathComponent("\(entry.id).png")
    if let img = Self.loadThumbnail(from: cached) {
      previewImages[entry.id] = img
      return
    }
    guard networkEnabled,
          let rawURL = entry.preview,
          let url = URL(string: rawURL),
          CharacterPackConstants.isAllowedURL(url) else { return }
    Task.detached(priority: .utility) { [weak self] in
      guard let self = self else { return }
      do {
        let (data, response) = try await self.session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: self.previewCacheURL, withIntermediateDirectories: true)
        try? data.write(to: cached, options: .atomic)
        guard let img = Self.loadThumbnail(from: cached) else { return }
        await MainActor.run {
          self.previewImages[entry.id] = img
        }
      } catch {
        // Ignore transient thumbnail fetch errors.
      }
    }
  }

  func download(entry: CharacterCatalogEntry, networkEnabled: Bool) {
    guard networkEnabled else {
      downloadStates[entry.id] = .failed(CharacterPackError.networkDisabled.localizedDescription)
      return
    }
    guard activeDownloads[entry.id] == nil else { return }
    setAsideIDs.remove(entry.id)
    downloadStates[entry.id] = .downloading(0)

    let task = Task { [weak self] in
      guard let self = self else { return }
      do {
        try await self.performDownloadAndInstall(entry: entry)
        self.downloadStates[entry.id] = .installed
      } catch is CancellationError {
        self.downloadStates[entry.id] = self.installedPacks[entry.id] != nil ? .installed : .idle
      } catch {
        self.downloadStates[entry.id] = .failed(error.localizedDescription)
      }
      self.activeDownloads.removeValue(forKey: entry.id)
      self.activeURLTasks.removeValue(forKey: entry.id)
    }
    activeDownloads[entry.id] = task
  }

  func cancelDownload(id: String, markSetAside: Bool = true) {
    if markSetAside { setAsideIDs.insert(id) }
    activeURLTasks[id]?.cancel()
    activeURLTasks.removeValue(forKey: id)
    activeDownloads[id]?.cancel()
    activeDownloads.removeValue(forKey: id)
    downloadStates[id] = installedPacks[id] != nil ? .installed : .idle
  }

  func remove(id: String) {
    cancelDownload(id: id, markSetAside: true)
    let target = rootURL.appendingPathComponent(id, isDirectory: true)
    try? FileManager.default.removeItem(at: target)
    installedPacks.removeValue(forKey: id)
    downloadStates[id] = .idle
  }

  func stopAutoDownload() {
    autoDownloadTask?.cancel()
    autoDownloadTask = nil
    autoStatus = nil
    for entry in catalog where installedPacks[entry.id] == nil {
      setAsideIDs.insert(entry.id)
      if case .queued = downloadStates[entry.id] {
        downloadStates[entry.id] = .idle
      }
    }
  }

  func startAutoDownloadIfNeeded(preferredVendors: [String], networkEnabled: Bool) {
    guard networkEnabled, autoDownloadTask == nil else { return }
    autoDownloadTask = Task { [weak self] in
      guard let self = self else { return }
      defer {
        self.autoDownloadTask = nil
        self.autoStatus = nil
      }
      if self.catalog.isEmpty {
        await self.refreshCatalog(force: true, networkEnabled: networkEnabled)
      }
      let prefSet = Set(preferredVendors.map { $0.lowercased() })
      let queue = self.catalog.filter { entry in
        self.installedPacks[entry.id] == nil && !self.setAsideIDs.contains(entry.id)
      }.sorted { a, b in
        let ap = a.vendors.contains { prefSet.contains($0) } ? 0 : 1
        let bp = b.vendors.contains { prefSet.contains($0) } ? 0 : 1
        return ap < bp
      }
      guard !queue.isEmpty else { return }
      var done = 0
      for entry in queue {
        if Task.isCancelled { break }
        self.autoStatus = "正在准备 \(entry.displayName)（\(done)/\(queue.count)）"
        self.downloadStates[entry.id] = .queued
        do {
          try await self.performDownloadAndInstall(entry: entry)
          self.downloadStates[entry.id] = .installed
          done += 1
        } catch is CancellationError {
          self.downloadStates[entry.id] = .idle
          break
        } catch {
          self.downloadStates[entry.id] = .failed(error.localizedDescription)
          break
        }
      }
    }
  }

  private func performDownloadAndInstall(entry: CharacterCatalogEntry) async throws {
    guard CharacterPackConstants.isSafeID(entry.id) else {
      throw CharacterPackError.invalidManifest("非法 ID: \(entry.id)")
    }
    guard let url = URL(string: entry.url), CharacterPackConstants.isAllowedURL(url) else {
      throw CharacterPackError.disallowedURL(entry.url)
    }

    let delegate = PackDownloadDelegate { [weak self] frac in
      Task { @MainActor in
        self?.downloadStates[entry.id] = .downloading(frac)
      }
    }
    let cfg = URLSessionConfiguration.default
    cfg.timeoutIntervalForRequest = 60
    cfg.timeoutIntervalForResource = 600
    cfg.waitsForConnectivity = true
    let dlSession = URLSession(configuration: cfg, delegate: delegate, delegateQueue: nil)
    defer { dlSession.finishTasksAndInvalidate() }

    let (zipURL, response) = try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { (cont: CheckedContinuation<(URL, URLResponse), Error>) in
        delegate.continuation = cont
        let task = dlSession.downloadTask(with: url)
        self.activeURLTasks[entry.id] = task
        task.resume()
      }
    } onCancel: {
      Task { @MainActor in
        self.activeURLTasks[entry.id]?.cancel()
      }
    }
    defer { try? FileManager.default.removeItem(at: zipURL) }

    if let http = response as? HTTPURLResponse, http.statusCode != 200 {
      throw CharacterPackError.httpStatus(http.statusCode)
    }

    downloadStates[entry.id] = .verifying
    let fm = FileManager.default
    let attrs = try fm.attributesOfItem(atPath: zipURL.path)
    let actualSize = (attrs[.size] as? NSNumber)?.int64Value ?? 0
    guard actualSize == entry.size else {
      throw CharacterPackError.sizeMismatch(expected: entry.size, actual: actualSize)
    }

    let computedSHA = try Self.sha256Hex(of: zipURL)
    guard computedSHA.lowercased() == entry.sha256.lowercased() else {
      throw CharacterPackError.checksumMismatch
    }

    downloadStates[entry.id] = .installing
    let staging = fm.temporaryDirectory.appendingPathComponent("agentsignal-unpack-\(UUID().uuidString)", isDirectory: true)
    try fm.createDirectory(at: staging, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: staging) }

    let unzipError = try await Task.detached(priority: .userInitiated) { () -> String? in
      let proc = Process()
      proc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
      proc.arguments = ["-x", "-k", zipURL.path, staging.path]
      let pipe = Pipe()
      proc.standardError = pipe
      try proc.run()
      proc.waitUntilExit()
      if proc.terminationStatus != 0 {
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? "exit \(proc.terminationStatus)"
      }
      return nil
    }.value

    if let unzipError = unzipError {
      throw CharacterPackError.unzipFailed(unzipError)
    }

    let symlinkError = await Task.detached(priority: .userInitiated) { () -> String? in
      Self.findSymlink(in: staging)
    }.value
    if let bad = symlinkError {
      throw CharacterPackError.invalidManifest("不允许符号链接：\(bad)")
    }

    let manifestURL = staging.appendingPathComponent("manifest.json")
    let manifestData = try Data(contentsOf: manifestURL)
    let manifest = try JSONDecoder().decode(CharacterManifest.self, from: manifestData)
    try CharacterManifest.validate(manifest, expectedID: entry.id, rootURL: staging)

    try fm.createDirectory(at: rootURL, withIntermediateDirectories: true)
    let destination = rootURL.appendingPathComponent(entry.id, isDirectory: true)
    if fm.fileExists(atPath: destination.path) {
      let _ = try fm.replaceItemAt(destination, withItemAt: staging)
    } else {
      try fm.moveItem(at: staging, to: destination)
    }

    let pack = InstalledCharacterPack(manifest: manifest, folderURL: destination)
    installedPacks[entry.id] = pack
    if let img = Self.loadThumbnail(from: pack.previewURL) {
      previewImages[entry.id] = img
    }
  }

  nonisolated private static func findSymlink(in root: URL) -> String? {
    let fm = FileManager.default
    guard let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: [.isSymbolicLinkKey]) else {
      return nil
    }
    while let itemURL = enumerator.nextObject() as? URL {
      if let values = try? itemURL.resourceValues(forKeys: [.isSymbolicLinkKey]),
         values.isSymbolicLink == true {
        return itemURL.lastPathComponent
      }
    }
    return nil
  }

  nonisolated private static func sha256Hex(of fileURL: URL) throws -> String {
    let handle = try FileHandle(forReadingFrom: fileURL)
    defer { try? handle.close() }
    var hasher = SHA256()
    while true {
      let chunk = try handle.read(upToCount: 1_048_576) ?? Data()
      if chunk.isEmpty { break }
      hasher.update(data: chunk)
    }
    return hasher.finalize().map { String(format: "%02x", $0) }.joined()
  }
}
