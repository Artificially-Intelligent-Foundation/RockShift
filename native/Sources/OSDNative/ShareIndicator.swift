import CoreMedia
import Foundation
import ScreenCaptureKit

/// Shows macOS's window-sharing indicator on every window the executor works on, from the first
/// request that names the app until shortly after `reset`, so the person can see which window is
/// being driven.
///
/// The indicator is AppKit's own: a purple pill that the target app draws at its window's
/// top-left while a ScreenCaptureKit stream captures that single window (it is also how macOS
/// marks a window shared in a call). Single-shot `SCScreenshotManager` captures never show it, so a
/// 2x2, 1 fps single-window `SCStream` is held open; its frames are dropped. After `reset` it stays
/// `linger` seconds, so it does not blink off while an agent thinks between requests. The person can
/// stop it from the pill; that app then stays unmarked until the indicators end.
/// OPENSKYDIVE_INDICATOR=0 disables it.
actor ShareIndicator {
    static let shared = ShareIndicator()
    static let enabled = ProcessInfo.processInfo.environment["OPENSKYDIVE_INDICATOR"] != "0"
    /// A client that never resets loses its indicator after this long without a request.
    private static let idleLimit: TimeInterval = 60
    private static let linger: TimeInterval = 4
    private static let queue = DispatchQueue(label: "openskydive.share-indicator")

    private struct Entry { let window: CGWindowID; let stream: SCStream; let sink: Sink }
    private var streams: [pid_t: Entry] = [:]
    private var starting: Set<pid_t> = []
    private var declined: Set<pid_t> = []
    private var lastRequest = Date()
    private var watchdog: Task<Void, Never>?
    private var pendingStop: Task<Void, Never>?
    private var pendingStops: [pid_t: Task<Void, Never>] = [:]
    private var generation = 0
    private var pidGeneration: [pid_t: Int] = [:]

    /// Marks `window` of `pid`. `replace` moves an existing indicator to this window (the window
    /// a screenshot was taken of); otherwise the app's current indicator stays where it is.
    /// Awaited by the router, so its order against `clear` holds; the stream starts in the background.
    func show(pid: pid_t, window: CGWindowID?, replace: Bool) {
        guard Self.enabled, let window else { return }
        pendingStop?.cancel()
        pendingStop = nil
        pendingStops.removeValue(forKey: pid)?.cancel()
        lastRequest = Date()
        armWatchdog()
        let gen = generation
        let pgen = pidGeneration[pid, default: 0]
        Task { await self.start(pid: pid, window: window, replace: replace, gen: gen, pgen: pgen) }
    }

    /// Ends `pid`'s indicator `linger` seconds after a reset that named its app (requests on
    /// other apps may still be running, and keep theirs) unless another request on it comes first.
    func clear(pid: pid_t) {
        pendingStops.removeValue(forKey: pid)?.cancel()
        pendingStops[pid] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Self.linger * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await self?.stop(pid: pid)
        }
    }

    private func stop(pid: pid_t) async {
        pendingStops[pid] = nil
        pidGeneration[pid, default: 0] += 1
        if let e = streams.removeValue(forKey: pid) { try? await e.stream.stopCapture() }
    }

    /// Ends every indicator `linger` seconds after the executor's `reset` (the end of every
    /// request) unless another request comes first.
    func clear() {
        pendingStop?.cancel()
        pendingStop = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Self.linger * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await self?.stopAll()
        }
    }

    private func start(pid: pid_t, window: CGWindowID, replace: Bool, gen: Int, pgen: Int) async {
        if declined.contains(pid) || starting.contains(pid) { return }
        if let cur = streams[pid], cur.window == window || !replace { return }
        starting.insert(pid)
        defer { starting.remove(pid) }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            guard let win = content.windows.first(where: { $0.windowID == window }) else { return }
            let cfg = SCStreamConfiguration()
            cfg.width = 2
            cfg.height = 2
            cfg.minimumFrameInterval = CMTime(value: 1, timescale: 1)
            cfg.queueDepth = 3
            cfg.showsCursor = false
            cfg.capturesAudio = false
            let sink = Sink(pid: pid, window: window)
            let filter = SCContentFilter(desktopIndependentWindow: win)
            let stream = SCStream(filter: filter, configuration: cfg, delegate: sink)
            try stream.addStreamOutput(sink, type: .screen, sampleHandlerQueue: Self.queue)
            try await stream.startCapture()
            guard gen == generation, pgen == pidGeneration[pid, default: 0] else { try? await stream.stopCapture(); return }
            let old = streams.updateValue(Entry(window: window, stream: stream, sink: sink), forKey: pid)
            if let old { try? await old.stream.stopCapture() }
        } catch {
            let msg = "OSDNative share indicator, pid \(pid) window \(window): \(error.localizedDescription)\n"
            fputs(msg, stderr)
        }
    }

    private func stopAll() async {
        generation += 1
        let all = streams.values
        streams.removeAll()
        declined.removeAll()
        // Timers are cancelled last: stopAll may run inside one of them.
        let timers = [pendingStop, watchdog] + Array(pendingStops.values)
        pendingStop = nil
        pendingStops.removeAll()
        watchdog = nil
        for e in all { try? await e.stream.stopCapture() }
        timers.forEach { $0?.cancel() }
    }

    /// The stream ended on its own: the window closed, the app quit, or the person stopped
    /// sharing from the pill (then this app is not marked again until the indicators end).
    fileprivate func ended(pid: pid_t, window: CGWindowID, byPerson: Bool) {
        if streams[pid]?.window == window { streams.removeValue(forKey: pid) }
        if byPerson { declined.insert(pid) }
    }

    private func armWatchdog() {
        guard watchdog == nil else { return }
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                await self?.expireIfIdle()
            }
        }
    }

    private func expireIfIdle() async {
        guard Date().timeIntervalSince(lastRequest) > Self.idleLimit else { return }
        fputs("OSDNative share indicator: no request for \(Int(Self.idleLimit)) s, stopping\n", stderr)
        await stopAll()
    }
}

/// Receives (and drops) the indicator stream's frames and reports when the stream stops.
private final class Sink: NSObject, SCStreamOutput, SCStreamDelegate {
    let pid: pid_t
    let window: CGWindowID
    init(pid: pid_t, window: CGWindowID) { self.pid = pid; self.window = window }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {}

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        let byPerson = (error as NSError).code == SCStreamError.userStopped.rawValue
        let (pid, window) = (pid, window)
        Task { await ShareIndicator.shared.ended(pid: pid, window: window, byPerson: byPerson) }
    }
}
