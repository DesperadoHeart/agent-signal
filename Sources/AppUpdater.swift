import AppKit
import CryptoKit
import Foundation

struct AppReleaseInfo: Equatable, Sendable {
  let version: String
  let tagName: String
  let title: String
  let body: String
  let htmlURL: URL
  let assetName: String?
  let assetURL: URL?
  let assetSize: Int64?
  let expectedSHA256: String?
  let publishedAt: String?
}

enum AppUpdateStatus: Equatable {
  case idle
  case checking
  case upToDate(Date)
  case updateAvailable(AppReleaseInfo)
  case downloading(Double, AppReleaseInfo)
  case verifying(AppReleaseInfo)
  case installing(AppReleaseInfo)
  case failed(String)
}

enum AppUpdateConstants {
  static let repoOwner = "DesperadoHeart"
  static let repoName = "agent-signal"
  static let repoURL = URL(string: "https://github.com/\(repoOwner)/\(repoName)")!
  static let releasesURL = URL(string: "https://github.com/\(repoOwner)/\(repoName)/releases")!
  static let latestReleaseAPI = URL(string: "https://api.github.com/repos/\(repoOwner)/\(repoName)/releases/latest")!
  static let allowedHosts: Set<String> = [
    "api.github.com",
    "github.com",
    "objects.githubusercontent.com",
    "release-assets.githubusercontent.com"
  ]

  static func isAllowedURL(_ url: URL) -> Bool {
    guard url.scheme?.lowercased() == "https",
          let host = url.host?.lowercased() else { return false }
    return allowedHosts.contains(host)
  }

  static func normalizeVersion(_ raw: String) -> String {
    var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
      trimmed.removeFirst()
    }
    if let dash = trimmed.firstIndex(of: "-") {
      trimmed = String(trimmed[..<dash])
    }
    return trimmed
  }

  static func parseVersionSegments(_ raw: String) -> [Int] {
    normalizeVersion(raw)
      .split(separator: ".")
      .compactMap { Int($0) }
  }

  static func isNewerVersion(remote: String, than local: String) -> Bool {
    let rSegs = parseVersionSegments(remote)
    let lSegs = parseVersionSegments(local)
    guard !rSegs.isEmpty, !lSegs.isEmpty else { return false }
    let count = max(rSegs.count, lSegs.count)
    for i in 0..<count {
      let r = i < rSegs.count ? rSegs[i] : 0
      let l = i < lSegs.count ? lSegs[i] : 0
      if r != l { return r > l }
    }
    return false
  }

  static func extractSHA256(from notes: String) -> String? {
    let pattern = "(?i)sha-?256\\s*[:=]?\\s*([0-9a-f]{64})"
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
    let range = NSRange(notes.startIndex..., in: notes)
    guard let match = regex.firstMatch(in: notes, range: range),
          let hexRange = Range(match.range(at: 1), in: notes) else { return nil }
    return String(notes[hexRange]).lowercased()
  }
}

private struct GitHubReleasePayload: Decodable {
  struct Asset: Decodable {
    let name: String
    let size: Int64
    let browser_download_url: String
  }
  let tag_name: String
  let name: String?
  let body: String?
  let html_url: String
  let draft: Bool?
  let prerelease: Bool?
  let published_at: String?
  let assets: [Asset]
}

private final class UpdaterRedirectDelegate: NSObject, URLSessionDownloadDelegate, URLSessionTaskDelegate {
  var onProgress: ((Double) -> Void)?
  var continuation: CheckedContinuation<(URL, URLResponse), Error>?
  private var downloadedTempURL: URL?
  private var finalResponse: URLResponse?

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    if let url = request.url, AppUpdateConstants.isAllowedURL(url) {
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
    onProgress?(min(1.0, max(0.0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))))
  }

  func urlSession(
    _ session: URLSession,
    downloadTask: URLSessionDownloadTask,
    didFinishDownloadingTo location: URL
  ) {
    let fm = FileManager.default
    let safeTemp = fm.temporaryDirectory.appendingPathComponent("agentsignal-update-\(UUID().uuidString).zip")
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
      cont.resume(throwing: NSError(domain: "AppUpdater", code: -1, userInfo: [NSLocalizedDescriptionKey: "下载文件丢失"]))
      return
    }
    cont.resume(returning: (temp, resp))
  }
}

@MainActor final class AppUpdater: ObservableObject {
  static let shared = AppUpdater()

  @Published private(set) var status: AppUpdateStatus = .idle
  @Published private(set) var lastCheckedAt: Date? = nil
  @Published private(set) var availableRelease: AppReleaseInfo? = nil

  private var activeDownloadTask: URLSessionDownloadTask? = nil
  private var isCheckingInternal = false
  private let redirectDelegate = UpdaterRedirectDelegate()
  private var apiSession: URLSession!

  init() {
    let cfg = URLSessionConfiguration.default
    cfg.timeoutIntervalForRequest = 20
    cfg.timeoutIntervalForResource = 60
    cfg.waitsForConnectivity = false
    self.apiSession = URLSession(configuration: cfg, delegate: redirectDelegate, delegateQueue: nil)
  }

  var currentVersion: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "2.1.0"
  }

  var currentBuild: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "11"
  }

  var hasUpdate: Bool {
    availableRelease != nil
  }

  func checkForUpdates(force: Bool = false, networkEnabled: Bool) async {
    guard networkEnabled else {
      if force { status = .failed("已关闭联网功能") }
      return
    }
    if isCheckingInternal { return }
    if !force, let last = lastCheckedAt, Date().timeIntervalSince(last) < 600 {
      return
    }
    isCheckingInternal = true
    status = .checking
    defer { isCheckingInternal = false }

    do {
      var req = URLRequest(url: AppUpdateConstants.latestReleaseAPI)
      req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
      req.setValue("AgentSignal/\(currentVersion)", forHTTPHeaderField: "User-Agent")
      let (data, response) = try await apiSession.data(for: req)
      if let http = response as? HTTPURLResponse {
        if http.statusCode == 404 {
          availableRelease = nil
          let now = Date()
          lastCheckedAt = now
          status = .upToDate(now)
          return
        }
        guard http.statusCode == 200 else {
          status = .failed("检查更新失败（HTTP \(http.statusCode)）")
          return
        }
      }

      let payload = try JSONDecoder().decode(GitHubReleasePayload.self, from: data)
      let now = Date()
      lastCheckedAt = now

      if payload.draft == true || payload.prerelease == true {
        availableRelease = nil
        status = .upToDate(now)
        return
      }

      let remoteVersion = AppUpdateConstants.normalizeVersion(payload.tag_name)
      guard AppUpdateConstants.isNewerVersion(remote: remoteVersion, than: currentVersion) else {
        availableRelease = nil
        status = .upToDate(now)
        return
      }

      let htmlURL = URL(string: payload.html_url) ?? AppUpdateConstants.releasesURL
      let macAsset = payload.assets.first(where: {
        $0.name.lowercased().hasSuffix(".zip") && $0.name.lowercased().contains("macos")
      }) ?? payload.assets.first(where: { $0.name.lowercased().hasSuffix(".zip") })
      let assetURL = macAsset.flatMap { URL(string: $0.browser_download_url) }
      let validAssetURL = (assetURL.flatMap { AppUpdateConstants.isAllowedURL($0) ? $0 : nil })
      let notes = payload.body ?? ""

      let info = AppReleaseInfo(
        version: remoteVersion,
        tagName: payload.tag_name,
        title: payload.name ?? payload.tag_name,
        body: notes,
        htmlURL: htmlURL,
        assetName: macAsset?.name,
        assetURL: validAssetURL,
        assetSize: macAsset?.size,
        expectedSHA256: AppUpdateConstants.extractSHA256(from: notes),
        publishedAt: payload.published_at
      )
      availableRelease = info
      status = .updateAvailable(info)
    } catch {
      status = .failed("检查更新失败：\(error.localizedDescription)")
    }
  }

  func installUpdate(_ info: AppReleaseInfo, networkEnabled: Bool) {
    guard networkEnabled else {
      status = .failed("已关闭联网功能")
      return
    }
    guard let assetURL = info.assetURL, AppUpdateConstants.isAllowedURL(assetURL) else {
      NSWorkspace.shared.open(info.htmlURL)
      return
    }
    Task { [weak self] in
      guard let self = self else { return }
      do {
        try await self.performUpdate(info: info, assetURL: assetURL)
      } catch is CancellationError {
        self.status = .updateAvailable(info)
      } catch {
        self.status = .failed("更新失败：\(error.localizedDescription)")
      }
      self.activeDownloadTask = nil
    }
  }

  func cancelDownload() {
    activeDownloadTask?.cancel()
    activeDownloadTask = nil
    if let info = availableRelease {
      status = .updateAvailable(info)
    } else {
      status = .idle
    }
  }

  private func performUpdate(info: AppReleaseInfo, assetURL: URL) async throws {
    status = .downloading(0, info)

    let delegate = UpdaterRedirectDelegate()
    delegate.onProgress = { [weak self] frac in
      Task { @MainActor in
        self?.status = .downloading(frac, info)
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
        let task = dlSession.downloadTask(with: assetURL)
        self.activeDownloadTask = task
        task.resume()
      }
    } onCancel: {
      Task { @MainActor in
        self.activeDownloadTask?.cancel()
      }
    }
    defer { try? FileManager.default.removeItem(at: zipURL) }

    if let http = response as? HTTPURLResponse, http.statusCode != 200 {
      throw NSError(domain: "AppUpdater", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"])
    }

    status = .verifying(info)
    let fm = FileManager.default
    if let expectedSize = info.assetSize, expectedSize > 0 {
      let attrs = try fm.attributesOfItem(atPath: zipURL.path)
      let actualSize = (attrs[.size] as? NSNumber)?.int64Value ?? 0
      guard actualSize == expectedSize else {
        throw NSError(domain: "AppUpdater", code: -2, userInfo: [NSLocalizedDescriptionKey: "安装包大小校验失败"])
      }
    }
    if let expectedSHA = info.expectedSHA256 {
      let actualSHA = try Self.sha256Hex(of: zipURL)
      guard actualSHA.lowercased() == expectedSHA.lowercased() else {
        throw NSError(domain: "AppUpdater", code: -3, userInfo: [NSLocalizedDescriptionKey: "SHA-256 校验失败"])
      }
    }

    status = .installing(info)
    let staging = fm.temporaryDirectory.appendingPathComponent("agentsignal-update-stage-\(UUID().uuidString)", isDirectory: true)
    try fm.createDirectory(at: staging, withIntermediateDirectories: true)

    let unzipError = await Task.detached(priority: .userInitiated) { () -> String? in
      let proc = Process()
      proc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
      proc.arguments = ["-x", "-k", zipURL.path, staging.path]
      let pipe = Pipe()
      proc.standardError = pipe
      do {
        try proc.run()
        proc.waitUntilExit()
        if proc.terminationStatus != 0 {
          let err = pipe.fileHandleForReading.readDataToEndOfFile()
          return String(data: err, encoding: .utf8) ?? "ditto exit \(proc.terminationStatus)"
        }
        return nil
      } catch {
        return error.localizedDescription
      }
    }.value

    if let err = unzipError {
      try? fm.removeItem(at: staging)
      throw NSError(domain: "AppUpdater", code: -4, userInfo: [NSLocalizedDescriptionKey: "解压失败：\(err)"])
    }

    guard let newAppURL = Self.locateAppBundle(in: staging) else {
      try? fm.removeItem(at: staging)
      throw NSError(domain: "AppUpdater", code: -5, userInfo: [NSLocalizedDescriptionKey: "未在安装包中找到 Agent Signal.app"])
    }

    guard Self.hasValidBundleAndSignature(appURL: newAppURL) else {
      try? fm.removeItem(at: staging)
      throw NSError(domain: "AppUpdater", code: -6, userInfo: [NSLocalizedDescriptionKey: "新版本签名或 Bundle ID 校验失败"])
    }

    let currentAppURL = Bundle.main.bundleURL
    let parentDir = currentAppURL.deletingLastPathComponent()
    guard currentAppURL.pathExtension == "app", fm.isWritableFile(atPath: parentDir.path) else {
      // Fall back to revealing downloaded app in Finder if running from a read-only location.
      NSWorkspace.shared.activateFileViewerSelecting([newAppURL])
      status = .failed("当前目录不可写，已在 Finder 打开新版应用，请手动替换")
      return
    }

    let scriptURL = fm.temporaryDirectory.appendingPathComponent("agentsignal-swap-\(UUID().uuidString).sh")
    let backupURL = fm.temporaryDirectory.appendingPathComponent("agentsignal-backup-\(UUID().uuidString).app")
    let pid = ProcessInfo.processInfo.processIdentifier
    let script = """
    #!/bin/sh
    set -e
    PID="$1"
    OLD_APP="$2"
    NEW_APP="$3"
    BACKUP_APP="$4"
    STAGE_DIR="$5"
    SELF_SCRIPT="$6"
    for i in $(seq 1 50); do
      if ! kill -0 "$PID" 2>/dev/null; then break; fi
      sleep 0.1
    done
    if [ -d "$OLD_APP" ]; then
      mv "$OLD_APP" "$BACKUP_APP"
    fi
    if mv "$NEW_APP" "$OLD_APP"; then
      rm -rf "$BACKUP_APP" "$STAGE_DIR"
      open "$OLD_APP"
    else
      if [ -d "$BACKUP_APP" ]; then mv "$BACKUP_APP" "$OLD_APP"; fi
      rm -rf "$STAGE_DIR"
    fi
    rm -f "$SELF_SCRIPT"
    """
    try script.write(to: scriptURL, atomically: true, encoding: .utf8)
    try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)

    let launcher = Process()
    launcher.executableURL = URL(fileURLWithPath: "/bin/sh")
    launcher.arguments = [
      scriptURL.path,
      String(pid),
      currentAppURL.path,
      newAppURL.path,
      backupURL.path,
      staging.path,
      scriptURL.path
    ]
    try launcher.run()
    NSApp.terminate(nil)
  }

  nonisolated private static func locateAppBundle(in root: URL) -> URL? {
    let fm = FileManager.default
    guard let enumerator = fm.enumerator(
      at: root,
      includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
      options: [.skipsHiddenFiles]
    ) else { return nil }
    while let url = enumerator.nextObject() as? URL {
      if let vals = try? url.resourceValues(forKeys: [.isSymbolicLinkKey]), vals.isSymbolicLink == true {
        return nil
      }
      if url.lastPathComponent == "Agent Signal.app" {
        return url
      }
    }
    return nil
  }

  nonisolated private static func hasValidBundleAndSignature(appURL: URL) -> Bool {
    guard let bundle = Bundle(url: appURL),
          bundle.bundleIdentifier == "local.agentsignal.desktop" else {
      return false
    }
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
    proc.arguments = ["--verify", "--deep", "--strict", appURL.path]
    do {
      try proc.run()
      proc.waitUntilExit()
      return proc.terminationStatus == 0
    } catch {
      return false
    }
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
