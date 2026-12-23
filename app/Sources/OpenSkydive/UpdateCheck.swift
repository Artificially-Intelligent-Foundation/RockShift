// Automatic update check, background download, verification, staging and restart.
// Reads GitHub's `releases/latest` (or OPENSKYDIVE_UPDATE_FEED for local/scripted checks) 10 s after launch,
// every 6 h, and on user action. When autoDownloadUpdates is on (default), a newer release is downloaded,
// SHA-256 + signature verified and staged in the background; clicking "Update & Restart" swaps it in and
// relaunches, and a normal quit also swaps the staged build in so the next launch opens it.
import AppKit
import Foundation

enum UpdateState: Equatable {
    case upToDate
    case available(UpdateRelease)
    case downloading(UpdateRelease, Double)
    case verifying(UpdateRelease)
    case ready(UpdateRelease, URL)
    case installing(UpdateRelease)
    case failed(UpdateRelease?, String)
}

@MainActor
final class UpdateCheck: ObservableObject {
    static let shared = UpdateCheck()
    static let stateChanged = Notification.Name("OpenSkydiveUpdateStateChanged")

    private struct FeedRelease: Decodable { let tag_name: String; let html_url: String; let assets: [FeedAsset]? }
    private struct FeedAsset: Decodable { let name: String; let browser_download_url: String; let digest: String? }

    @Published private(set) var state: UpdateState = .upToDate {
        didSet { NotificationCenter.default.post(name: Self.stateChanged, object: nil) }
    }
    @Published private(set) var checking = false

    /// Called right before swapping/relaunching so the app stops its hosted service cleanly (reset()).
    var onPrepareQuit: (() -> Void)?

    private var timer: Timer?
    private var notifiedVersion: String?
    private var appliedOnRestart = false

    static var isCustomFeed: Bool {
        guard let s = ProcessInfo.processInfo.environment["OPENSKYDIVE_UPDATE_FEED"] else { return false }
        return !s.isEmpty
    }

    private static var feed: URL {
        if let custom = ProcessInfo.processInfo.environment["OPENSKYDIVE_UPDATE_FEED"], let url = URL(string: custom) { return url }
        return URL(string: "https://api.github.com/repos/Artificially-Intelligent-Foundation/RockShift/releases/latest")!
    }

    static var current: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    var available: (version: String, page: URL)? {
        switch state {
        case .available(let r), .downloading(let r, _), .verifying(let r), .ready(let r, _), .installing(let r):
            return (r.version, r.page)
        case .failed(let r?, _):
            return (r.version, r.page)
        case .upToDate, .failed(nil, _):
            return nil
        }
    }

    /// `resultPath` (launch option --update-result, scripted checks): check at once and write the outcome there.
    func start(resultPath: String? = nil) {
        if let resultPath {
            Task {
                let answered = await check(allowAutoDownload: false)
                let out: [String: Any] = [
                    "answered": answered, "current": Self.current,
                    "available": available?.version ?? NSNull(),
                    "page": available?.page.absoluteString ?? NSNull(),
                    "menu": menuTitle
                ]
                let data = try? JSONSerialization.data(withJSONObject: out, options: [.sortedKeys])
                FileManager.default.createFile(atPath: resultPath, contents: data)
            }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { Task { await self.check() } }
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { _ in
            Task { @MainActor in await UpdateCheck.shared.check() }
        }
    }

    /// Reads the feed; true when it answered. A failure keeps the last result.
    @discardableResult
    func check(allowAutoDownload: Bool = true) async -> Bool {
        guard !ControlBroker.enabled else { return false }
        guard !checking, !isBusy else { return false }
        checking = true
        defer { checking = false }

        var request = URLRequest(url: Self.feed, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let feedRel = try? JSONDecoder().decode(FeedRelease.self, from: data),
              let page = URL(string: feedRel.html_url) else { return false }

        let version = feedRel.tag_name.hasPrefix("v") ? String(feedRel.tag_name.dropFirst()) : feedRel.tag_name
        guard Self.isNewer(version, than: Self.current) else {
            if case .ready(_, let staged) = state { UpdateInstaller.discardStaged(staged) }
            state = .upToDate
            return true
        }
        let release = await Self.resolveRelease(feedRel, version: version, page: page)
        if case .ready(let existing, _) = state, existing == release { return true }
        if case .ready(_, let oldStaged) = state { UpdateInstaller.discardStaged(oldStaged) }

        state = .available(release)
        if allowAutoDownload && release.canSelfUpdate && AppSettings.shared.autoDownloadUpdates {
            startDownload(release)
        } else if allowAutoDownload {
            notifyOnce(release)
        }
        return true
    }

    func autoDownloadToggled(_ on: Bool) {
        if on, case .available(let release) = state { startDownload(release) }
    }

    func startDownload(_ release: UpdateRelease) {
        guard !isBusy else { return }
        guard release.canSelfUpdate else {
            NSWorkspace.shared.open(release.page)
            return
        }
        let hostApp = UpdateInstaller.hostAppURL
        let current = Self.current
        let custom = Self.isCustomFeed
        state = .downloading(release, 0)
        Task {
            do {
            let staged = try await UpdateInstaller.downloadAndStage(
                release, hostApp: hostApp, currentVersion: current, customFeed: custom,
                onProgress: { frac in Task { @MainActor in
                    if case .downloading(let r, _) = UpdateCheck.shared.state, r == release { UpdateCheck.shared.state = .downloading(release, frac) }
                }},
                onVerifying: { Task { @MainActor in UpdateCheck.shared.state = .verifying(release) } }
            )
                state = .ready(release, staged)
                notifyOnce(release)
            } catch let err as UpdateError {
                state = .failed(release, localizedError(err))
            } catch {
                state = .failed(release, String(ui: "Could not install the update."))
            }
        }
    }

    func installAndRestart() {
        guard !ControlBroker.enabled else { return }
        guard case .ready(let release, let staged) = state else { return }
        state = .installing(release)
        UpdateBanner.shared.dismiss()
        let hostApp = UpdateInstaller.hostAppURL
        onPrepareQuit?()
        do {
            try UpdateInstaller.swap(staged: staged, into: hostApp, currentVersion: Self.current)
            appliedOnRestart = true
            UpdateInstaller.scheduleRelaunch(hostApp)
            NSApp.terminate(nil)
        } catch let err as UpdateError {
            state = .failed(release, localizedError(err))
        } catch {
            state = .failed(release, String(ui: "Could not install the update."))
        }
    }

    /// Called on normal app quit: swaps a staged update in place so the next launch opens it.
    func applyOnQuit() {
        guard !appliedOnRestart, AppSettings.shared.autoDownloadUpdates,
              case .ready(_, let staged) = state else { return }
        try? UpdateInstaller.swap(staged: staged, into: UpdateInstaller.hostAppURL, currentVersion: Self.current)
    }

    /// Numeric comparison of dotted versions ("0.1.10" > "0.1.9"); missing parts count as 0.
    nonisolated static func isNewer(_ candidate: String, than current: String) -> Bool {
        let parts = { (s: String) in s.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 } }
        let a = parts(candidate), b = parts(current)
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    var menuTitle: String {
        switch state {
        case .upToDate: return String(ui: "Check for Updates…")
        case .available(let r): return String(ui: "Update Available (v\(r.version))…")
        case .downloading(let r, let p): return String(ui: "Downloading v\(r.version) (\(Int((p * 100).rounded()))%)…")
        case .verifying(let r): return String(ui: "Verifying v\(r.version)…")
        case .ready(let r, _): return String(ui: "Update & Restart (v\(r.version))")
        case .installing(let r): return String(ui: "Installing v\(r.version)…")
        case .failed(let r?, _): return String(ui: "Update Available (v\(r.version))…")
        case .failed(nil, _): return String(ui: "Check for Updates…")
        }
    }

    func menuAction() {
        switch state {
        case .ready:
            installAndRestart()
        case .available(let r), .failed(let r?, _):
            startDownload(r)
            UpdateBanner.shared.show(updater: self)
        case .downloading, .verifying, .installing:
            UpdateBanner.shared.show(updater: self)
        case .upToDate, .failed(nil, _):
            Task {
                let answered = await check()
                if available != nil {
                    UpdateBanner.shared.show(updater: self)
                    return
                }
                let alert = NSAlert()
                alert.messageText = answered ? String(ui: "RockShift is up to date") : String(ui: "Could not check for updates")
                alert.informativeText = answered ? String(ui: "Version \(Self.current) is the newest release.")
                    : String(ui: "Check your connection and try again.")
                NSApp.activate(ignoringOtherApps: true)
                alert.runModal()
            }
        }
    }

    /// Shows a preview of the update banner (for `--show update`).
    func previewBanner() {
        let dummy = UpdateRelease(version: "0.2.0", tag: "v0.2.0", page: Self.feed, assetName: "OpenSkydive-0.2.0.zip", assetURL: Self.feed, sha256: "")
        state = .ready(dummy, URL(fileURLWithPath: "/tmp"))
        UpdateBanner.shared.show(updater: self)
    }

    private var isBusy: Bool {
        switch state {
        case .downloading, .verifying, .installing: return true
        default: return false
        }
    }

    private func notifyOnce(_ release: UpdateRelease) {
        guard notifiedVersion != release.version else { return }
        notifiedVersion = release.version
        UpdateBanner.shared.show(updater: self)
    }

    private func localizedError(_ err: UpdateError) -> String {
        switch err {
        case .download: return String(ui: "Could not download the update.")
        case .checksum: return String(ui: "The downloaded update failed checksum verification.")
        case .extract: return String(ui: "Could not extract the update archive.")
        case .signature: return String(ui: "The update failed code signature verification.")
        case .notWritable: return String(ui: "Move RockShift to Applications to install updates automatically.")
        case .install: return String(ui: "Could not install the update.")
        }
    }

    private static func resolveRelease(_ rel: FeedRelease, version: String, page: URL) async -> UpdateRelease {
        let assets = rel.assets ?? []
        let exact = "RockShift-\(version).zip"
        guard let asset = assets.first(where: { $0.name == exact })
                ?? assets.first(where: { $0.name.hasPrefix("RockShift-") && $0.name.hasSuffix(".zip") }),
              let assetURL = URL(string: asset.browser_download_url) else {
            return UpdateRelease(version: version, tag: rel.tag_name, page: page, assetName: nil, assetURL: nil, sha256: nil)
        }
        var sha = parseSha256(asset.digest)
        if sha == nil, let sumsAsset = assets.first(where: { $0.name == "SHA256SUMS.txt" }),
           let sumsURL = URL(string: sumsAsset.browser_download_url),
           UpdateInstaller.allowsURL(sumsURL, customFeed: isCustomFeed),
           let (data, _) = try? await URLSession.shared.data(from: sumsURL),
           let text = String(data: data, encoding: .utf8) {
            sha = parseChecksumList(text, filename: asset.name)
        }
        return UpdateRelease(version: version, tag: rel.tag_name, page: page, assetName: asset.name, assetURL: assetURL, sha256: sha)
    }

    private static func parseSha256(_ digest: String?) -> String? {
        guard let digest else { return nil }
        let hex = digest.lowercased().hasPrefix("sha256:") ? String(digest.dropFirst(7)) : digest
        let clean = hex.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard clean.count == 64, clean.allSatisfy({ $0.isHexDigit }) else { return nil }
        return clean
    }

    private static func parseChecksumList(_ text: String, filename: String) -> String? {
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(whereSeparator: \.isWhitespace)
            if parts.count >= 2, String(parts[1]).trimmingCharacters(in: CharacterSet(charactersIn: "*")) == filename {
                return parseSha256(String(parts[0]))
            }
        }
        return nil
    }
}
