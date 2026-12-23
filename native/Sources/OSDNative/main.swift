import AppKit
import Darwin
import Foundation

/// ~/.local/state/openskydive, or Application Support when that cannot be created or written (a root-owned
/// ~/.local); the same order as the service's src/platform/statedir.js, so both find one socket.
private func stateDir() -> String {
    let home = NSHomeDirectory() as NSString
    let candidates = [home.appendingPathComponent(".local/state/openskydive"),
                      home.appendingPathComponent("Library/Application Support/OpenSkydive/state")]
    let fm = FileManager.default
    for dir in candidates {
        try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        var isDir: ObjCBool = false
        if fm.fileExists(atPath: dir, isDirectory: &isDir), isDir.boolValue, fm.isWritableFile(atPath: dir) { return dir }
    }
    return candidates[0]
}

private func acquireInstanceLock(at path: String) -> Int32? {
    let dir = (path as NSString).deletingLastPathComponent
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let fd = open(path, O_CREAT | O_RDWR, 0o600)
    guard fd >= 0 else { return nil }
    if flock(fd, LOCK_EX | LOCK_NB) != 0 {
        close(fd)
        return nil
    }
    let pidStr = "\(ProcessInfo.processInfo.processIdentifier)\n"
    ftruncate(fd, 0)
    _ = pidStr.withCString { write(fd, $0, strlen($0)) }
    return fd
}

private let controlMode = Bundle.main.bundleIdentifier == "fun.brezza.openskydive.control"

final class HelperDelegate: NSObject, NSApplicationDelegate {
    private var server: SocketServer?
    private let router = Router()
    private var sigTermSource: DispatchSourceSignal?
    private var sigIntSource: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let sockPath = controlMode
            ? (stateDir() as NSString).appendingPathComponent("control.sock")
            : ProcessInfo.processInfo.environment["OPENSKYDIVE_NATIVE_SOCK"]
                ?? (stateDir() as NSString).appendingPathComponent("native.sock")
        do {
            let srv: SocketServer
            if controlMode {
                _ = try SocketPeer.brokerRequirement()
                srv = SocketServer(path: sockPath, authorize: { fd in
                    guard let requirement = try? SocketPeer.brokerRequirement() else { return false }
                    return SocketPeer.matches(fd, requirement: requirement)
                }) { [router] req in
                    await router.handle(req)
                }
            } else {
                srv = SocketServer(path: sockPath) { [router] req in await router.handle(req) }
            }
            try srv.start()
            server = srv
            fputs("OSDNative listening on \(sockPath) (pid \(ProcessInfo.processInfo.processIdentifier))\n", stderr)
        } catch {
            fputs("OSDNative failed to start: \(error.localizedDescription)\n", stderr)
            NSApp.terminate(nil)
            return
        }
        installSignalHandlers()
    }

    func applicationWillTerminate(_ notification: Notification) {
        server?.stop()
    }

    private func installSignalHandlers() {
        signal(SIGTERM, SIG_IGN)
        signal(SIGINT, SIG_IGN)
        let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        term.setEventHandler { [weak self] in
            self?.server?.stop()
            NSApp.terminate(nil)
        }
        term.resume()
        sigTermSource = term

        let intr = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        intr.setEventHandler { [weak self] in
            self?.server?.stop()
            NSApp.terminate(nil)
        }
        intr.resume()
        sigIntSource = intr
    }
}

let lockPath = controlMode
    ? (stateDir() as NSString).appendingPathComponent("control.lock")
    : ProcessInfo.processInfo.environment["OPENSKYDIVE_NATIVE_LOCK"]
        ?? (stateDir() as NSString).appendingPathComponent("native.lock")
guard let lockFD = acquireInstanceLock(at: lockPath) else {
    // Another instance is already running; exit cleanly per contract.
    exit(0)
}
_ = lockFD

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let delegate = HelperDelegate()
app.delegate = delegate
app.run()
