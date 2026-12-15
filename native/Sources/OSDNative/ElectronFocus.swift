import AppKit
import ApplicationServices
import Foundation

/// Founder 2026-12-16 exception: background Electron web-area editors (e.g. Monaco in Cursor/VS Code)
/// drop synthetic keyboard events while inactive. Only for Electron apps, briefly activate the target,
/// send window-tagged key events, verify by readback, and immediately restore the previous front app
/// and key window. Never used for any other app class.
enum ElectronFocus {
    static func typeWithBriefFocus(app: ResolvedApp, text: String) throws -> [String: Any] {
        // Resolve the editor element before taking focus so foreground time stays under 1 s.
        AXHelpers.enableManualAccessibilityIfNeeded(pid: app.pid)
        let preEditable = TextInput.findEditableElement(pid: app.pid, isElectron: true)
        let before = preEditable.map { AXHelpers.str($0, kAXValueAttribute) } ?? ""

        let ms = try withBriefFocus(app: app) {
            let editable = preEditable ?? TextInput.findEditableElement(pid: app.pid, isElectron: true)
            if let el = editable {
                _ = AXUIElementSetAttributeValue(el, kAXFocusedAttribute as CFString, kCFBooleanTrue)
                usleep(20_000)
            }
            try TextInput.sendWindowTaggedText(pid: app.pid, text: text, paceUs: 3_000)
            guard let el = editable ?? TextInput.findEditableElement(pid: app.pid, isElectron: true) else {
                throw NativeError.needsFocus("no accessible editable element in Electron app")
            }
            if !TextInput.waitValueContains(el, text: text, before: before, timeoutMs: 300) {
                throw NativeError.needsFocus("Electron editor did not accept text with brief focus")
            }
        }
        return ["focusTaken": true, "focusMs": ms]
    }

    static func keyWithBriefFocus(app: ResolvedApp, spec: String) throws -> [String: Any] {
        let ms = try withBriefFocus(app: app) {
            try KeyInput.press(pid: app.pid, spec: spec)
            usleep(60_000)
        }
        return ["focusTaken": true, "focusMs": ms]
    }

    private static func withBriefFocus(app: ResolvedApp, body: () throws -> Void) throws -> Int {
        let prev = NSWorkspace.shared.frontmostApplication
        let prevWin = prev.flatMap { AXHelpers.mainWindowElement(pid: $0.processIdentifier) }
        if prev?.processIdentifier == app.pid {
            try body()
            return 0
        }

        let t0 = Date()
        let targetAX = AXUIElementCreateApplication(app.pid)
        _ = AXUIElementSetAttributeValue(targetAX, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        DispatchQueue.main.sync { _ = app.runningApp.activate(options: []) }
        if let targetWin = AXHelpers.mainWindowElement(pid: app.pid) {
            _ = AXUIElementPerformAction(targetWin, "AXRaise" as CFString)
        }
        let deadline = Date().addingTimeInterval(0.18)
        while Date() < deadline {
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == app.pid { break }
            usleep(15_000)
        }
        usleep(45_000)

        var bodyError: Error?
        do {
            try body()
        } catch {
            bodyError = error
        }

        if let prev {
            restore(prev: prev, prevWindow: prevWin)
        }
        let elapsedMs = Int(Date().timeIntervalSince(t0) * 1000)
        if let bodyError { throw bodyError }
        return elapsedMs
    }

    private static func restore(prev: NSRunningApplication, prevWindow: AXUIElement?) {
        let prevAX = AXUIElementCreateApplication(prev.processIdentifier)
        for _ in 0..<3 {
            _ = AXUIElementSetAttributeValue(prevAX, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
            DispatchQueue.main.sync { _ = prev.activate(options: []) }
            if let prevWindow {
                _ = AXUIElementPerformAction(prevWindow, "AXRaise" as CFString)
            }
            usleep(40_000)
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == prev.processIdentifier {
                return
            }
        }
    }
}
