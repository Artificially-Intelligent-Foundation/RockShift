// The three macOS approvals OpenSkydive needs, their live status and how to ask for each.
import AppKit
import AVFoundation
import ApplicationServices

enum Permission: String, CaseIterable, Identifiable {
    case screen, accessibility, microphone
    var id: String { rawValue }

    var title: String {
        switch self {
        case .screen: return String(ui: "Screen Recording")
        case .accessibility: return String(ui: "Accessibility")
        case .microphone: return String(ui: "Microphone")
        }
    }

    var detail: String {
        switch self {
        case .screen: return String(ui: "Lets RockShift look at the one window it is working in, even behind other windows.")
        case .accessibility: return String(ui: "Lets it read buttons and fields and click or type in background apps without moving your pointer.")
        case .microphone: return String(ui: "Only while you speak a task. Speech is turned into text on this Mac when macOS supports it.")
        }
    }

    var symbol: String {
        switch self {
        case .screen: return "rectangle.dashed.badge.record"
        case .accessibility: return "hand.point.up.left.and.text"
        case .microphone: return "mic"
        }
    }

    var settingsURL: URL {
        let anchor: String
        switch self {
        case .screen: anchor = "Privacy_ScreenCapture"
        case .accessibility: anchor = "Privacy_Accessibility"
        case .microphone: anchor = "Privacy_Microphone"
        }
        return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)")!
    }

    var granted: Bool {
        switch self {
        case .screen: return CGPreflightScreenCaptureAccess()
        case .accessibility: return AXIsProcessTrusted()
        case .microphone: return AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        }
    }

    /// Opens the permission's System Settings list and docks the drag helper on it.
    /// Avoids CGRequestScreenCaptureAccess / AXIsProcessTrustedWithOptions(prompt: true): those spawn
    /// macOS alert panels behind System Settings that macOS never auto-dismisses after Quit & Reopen.
    @MainActor
    func request() {
        switch self {
        case .screen:
            openSettings(); DragHelper.shared.present(for: self)
        case .accessibility:
            openSettings(); DragHelper.shared.present(for: self)
        case .microphone:
            switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .notDetermined: AVCaptureDevice.requestAccess(for: .audio) { _ in }
            default: openSettings()
            }
        }
    }

    func openSettings() { NSWorkspace.shared.open(settingsURL) }
}

enum Permissions {
    nonisolated static var independentHelper: String? {
        if ControlBroker.enabled { return ControlBroker.appURL.path }
        let env = ProcessInfo.processInfo.environment
        let data = try? Data(contentsOf: ConfigFile.defaultURL)
        let root = data.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] } ?? [:]
        let executor = root["executor"] as? [String: Any] ?? [:]
        let mode = env["OPENSKYDIVE_HELPER_LAUNCH"] ?? executor["helperLaunch"] as? String
        let path = env["OPENSKYDIVE_NATIVE_APP"] ?? executor["nativeApp"] as? String
        return mode == "independent" && !(path ?? "").isEmpty ? path : nil
    }
    static var allGranted: Bool { Permission.allCases.allSatisfy(\.granted) }
    /// Screen Recording and Accessibility are needed for core work; Microphone is optional until voice is used.
    static var requiredGranted: Bool { Permission.screen.granted && Permission.accessibility.granted }
}

/// Polls the grants once a second so the onboarding cards update as soon as macOS changes them.
@MainActor
final class PermissionStatus: ObservableObject {
    @Published var granted: [Permission: Bool] = [:]
    nonisolated(unsafe) private var timer: Timer?

    init() {
        refresh()
    }

    deinit {
        timer?.invalidate()
    }

    func start() {
        refresh()
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private var checking = false

    func refresh() {
        guard !checking else { return }
        checking = true
        let port = AppSettings.shared.servicePort
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { checking = false }
            let url = URL(string: "http://127.0.0.1:\(port)/helper/permissions")!
            var req = URLRequest(url: url, timeoutInterval: 2)
            req.cachePolicy = .reloadIgnoringLocalCacheData
            let data = try? await ControlBroker.session.data(for: req).0
            let helper = data.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] } ?? [:]
            let now: [Permission: Bool] = [
                .screen: helper["screenRecording"] as? Bool == true,
                .accessibility: helper["accessibility"] as? Bool == true,
                .microphone: Permission.microphone.granted,
            ]
            if now != granted { granted = now }
        }
    }

    var allGranted: Bool { Permission.allCases.allSatisfy { granted[$0] == true } }
    var requiredGranted: Bool { granted[.screen] == true && granted[.accessibility] == true }
}
