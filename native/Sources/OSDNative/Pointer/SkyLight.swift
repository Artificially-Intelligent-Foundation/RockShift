import AppKit
import CoreGraphics
import Foundation
import ObjectiveC

/// Which delivery route a request uses (`route` on `click`, `type`, `key`):
/// - omitted (default): `skylight` for Electron targets when `SkyLight.available`, `public` for others;
/// - `"public"`: forces the public `CGEventPostToPid` / `ElectronFocus` path;
/// - `"skylight"`: requests the SkyLight route for any target when `SkyLight.available`.
enum InputRoute {
    @TaskLocal static var requested: String?

    static func useSkyLight(for pid: pid_t) -> Bool {
        guard SkyLight.available else { return false }
        if requested == "public" { return false }
        if requested == "skylight" { return true }
        return AppResolver.isElectron(pid: pid)
    }
}

/// Private SkyLight route for background input, resolved once with dlsym; every entry point
/// reports whether it ran, so callers keep the public route as the fallback. The technique (the
/// post path, the keyboard authentication message, the per-process focus records) follows the
/// MIT-licensed trycua/cua Cua Driver; see NOTICE.md.
///
/// - `SLEventPostToPid` also tickles WindowServer's activity monitor, which the public
///   `CGEventPostToPid` skips; Chromium and Catalyst treat events without it as not live.
/// - On macOS 15+ WindowServer gates synthetic keyboard events for Chromium-like targets on an
///   attached `SLSEventAuthenticationMessage`.
/// - `SLPSPostEventRecordTo` delivers AppKit application events (activated or deactivated for one
///   window) into one process only: the target believes it is active, the front app stays front.
enum SkyLight {
    private typealias PostToPid = @convention(c) (pid_t, CGEvent) -> Void
    private typealias SetAuth = @convention(c) (CGEvent, UnsafeMutableRawPointer) -> Void
    private typealias SetWindowLocation = @convention(c) (CGEvent, Double, Double) -> Void
    private typealias PostRecord = @convention(c) (UnsafeRawPointer, UnsafeRawPointer) -> Int32
    private typealias MainConnection = @convention(c) () -> UInt32
    private typealias WindowOwner = @convention(c) (UInt32, UInt32, UnsafeMutablePointer<UInt32>) -> Int32
    private typealias ConnectionPSN = @convention(c) (UInt32, UnsafeMutableRawPointer) -> Int32
    private typealias AuthFactory = @convention(c) (UnsafeMutableRawPointer, UnsafeMutableRawPointer, UnsafeMutableRawPointer, Int32, UInt32) -> UnsafeMutableRawPointer?

    private static func sym<T>(_ name: String, _: T.Type) -> T? {
        _ = loaded
        guard let p = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) else { return nil }
        return unsafeBitCast(p, to: T.self)
    }

    private static let loaded: Bool =
        dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW) != nil
    private static let postToPid = sym("SLEventPostToPid", PostToPid.self)
    private static let setAuth = sym("SLEventSetAuthenticationMessage", SetAuth.self)
    private static let setWindowLoc = sym("CGEventSetWindowLocation", SetWindowLocation.self)
    private static let postRecord = sym("SLPSPostEventRecordTo", PostRecord.self)
    private static let mainConnection = sym("CGSMainConnectionID", MainConnection.self)
    private static let windowOwner = sym("SLSGetWindowOwner", WindowOwner.self)
    private static let connectionPSN = sym("SLSGetConnectionPSN", ConnectionPSN.self)
    private static let msgSend = sym("objc_msgSend", AuthFactory.self)

    static var available: Bool { postToPid != nil }

    /// The last non-zero status of a focus-record post (1002: this process has no usable
    /// WindowServer connection for the target), for `health`.
    nonisolated(unsafe) static var lastRecordStatus: Int32 = 0

    /// Post `event` to `pid` on the SkyLight route; `keyboard` attaches the authentication message.
    /// Falls back to the public route when the symbol is missing.
    static func post(_ event: CGEvent, to pid: pid_t, keyboard: Bool) {
        guard let postToPid else { event.postToPid(pid); return }
        if keyboard { attachAuthentication(event, pid: pid) }
        postToPid(pid, event)
    }

    /// Stamp the window-local point a real click carries (`CGEventSetWindowLocation`).
    @discardableResult
    static func setWindowLocation(_ event: CGEvent, _ point: CGPoint) -> Bool {
        guard let setWindowLoc else { return false }
        setWindowLoc(event, point.x, point.y)
        return true
    }

    private static func attachAuthentication(_ event: CGEvent, pid: pid_t) {
        let sel = NSSelectorFromString("messageWithEventRecord:pid:version:")
        // The class exists on macOS 14, the factory only from macOS 15.
        guard let cls = NSClassFromString("SLSEventAuthenticationMessage"),
              class_respondsToSelector(object_getClass(cls), sel),
              let msgSend, let setAuth, let record = eventRecord(event) else { return }
        let clsPtr = Unmanaged.passUnretained(cls as AnyObject).toOpaque()
        guard let selPtr = UnsafeMutableRawPointer(bitPattern: UInt(bitPattern: unsafeBitCast(sel, to: Int.self))),
              let msg = msgSend(clsPtr, selPtr, record, pid, 0) else { return }
        setAuth(event, msg)
    }

    /// The `SLSEventRecord *` inside a CGEvent: `{CFRuntimeBase, uint32_t, SLSEventRecord *}`,
    /// so offset 24 on 64-bit; 32 and 16 are probed in case the layout moves.
    private static func eventRecord(_ event: CGEvent) -> UnsafeMutableRawPointer? {
        let base = Unmanaged.passUnretained(event).toOpaque()
        for offset in [24, 32, 16] {
            if let p = base.load(fromByteOffset: offset, as: UnsafeMutableRawPointer?.self) { return p }
        }
        return nil
    }

    /// Tell `pid` that it became active (`active`) or inactive with `windowID` as its window,
    /// without changing the front process. Returns whether WindowServer accepted the record.
    @discardableResult
    static func postActivation(pid: pid_t, windowID: CGWindowID, active: Bool) -> Bool {
        var record = [UInt8](repeating: 0, count: 0xF8)
        record[0x04] = 0xF8
        record[0x08] = 0x0D // NSEventTypeAppKitDefined
        withUnsafeBytes(of: windowID.littleEndian) { record.replaceSubrange(0x3C..<0x40, with: $0) }
        record[0x8A] = active ? 0x01 : 0x02 // ApplicationActivated / ApplicationDeactivated
        return post(record: record, windowID: windowID)
    }

    /// Make `windowID` the key window inside `pid` without activating or raising it: the
    /// application-activated record, then the make-key record pair (event kinds 1 and 2), each to that
    /// process only. Chromium gives its page keyboard focus only in a key window (Monaco needs it).
    @discardableResult
    static func makeKey(pid: pid_t, windowID: CGWindowID) -> Bool {
        guard postActivation(pid: pid, windowID: windowID, active: true) else { return false }
        usleep(120_000) // the app drops the next record while it still handles this one
        var ok = true
        for kind: UInt8 in [0x01, 0x02] {
            var record = [UInt8](repeating: 0, count: 0xF8)
            record[0x04] = 0xF8
            record[0x08] = kind
            record[0x3A] = 0x10
            for i in 0x20..<0x30 { record[i] = 0xFF }
            withUnsafeBytes(of: windowID.littleEndian) { record.replaceSubrange(0x3C..<0x40, with: $0) }
            ok = post(record: record, windowID: windowID) && ok
        }
        return ok
    }

    private static func post(record: [UInt8], windowID: CGWindowID) -> Bool {
        guard let postRecord, var psn = processSerialNumber(windowID: windowID) else { return false }
        let status = withUnsafeBytes(of: &psn) { p in record.withUnsafeBytes { postRecord(p.baseAddress!, $0.baseAddress!) } }
        if status != 0 { lastRecordStatus = status }
        return status == 0
    }

    private static func processSerialNumber(windowID: CGWindowID) -> (UInt32, UInt32)? {
        guard let mainConnection, let windowOwner, let connectionPSN else { return nil }
        var owner: UInt32 = 0
        guard windowOwner(mainConnection(), windowID, &owner) == 0, owner != 0 else { return nil }
        var psn: (UInt32, UInt32) = (0, 0)
        guard withUnsafeMutableBytes(of: &psn, { connectionPSN(owner, $0.baseAddress!) }) == 0 else { return nil }
        return psn
    }
}
