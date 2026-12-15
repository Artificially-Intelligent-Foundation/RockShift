import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

final class Router {
    private let axStore = AXStore()
    private let stateLock = NSLock()
    private var lastFrameSize: [pid_t: CGSize] = [:]
    private var lastWindow: [pid_t: WindowInfo] = [:]

    func handle(_ req: [String: Any]) async -> [String: Any] {
        let id = req["id"]
        guard let op = req["op"] as? String else {
            return fail(id: id, error: NativeError.invalidArgs("missing op"))
        }
        do {
            var payload = try await dispatch(op: op, req: req)
            payload["ok"] = true
            if let id { payload["id"] = id }
            return payload
        } catch {
            return fail(id: id, error: error)
        }
    }

    private func dispatch(op: String, req: [String: Any]) async throws -> [String: Any] {
        switch op {
        case "ping", "health":
            return [
                "accessibility": AXIsProcessTrusted(),
                "screenRecording": CGPreflightScreenCaptureAccess(),
                "pid": ProcessInfo.processInfo.processIdentifier,
            ]
        case "reset":
            // Element indices stay valid across requests (a client observes in one request and
            // clicks in the next) until the next ax of the app replaces them; dead apps are dropped.
            axStore.prune { NSRunningApplication(processIdentifier: $0) != nil }
            clearFrameState()
            await ShareIndicator.shared.clear()
            return [:]
        case "ax":
            let app = try await requireApp(req)
            let text = try AXTree.dump(app: app, store: axStore)
            return ["text": text]
        case "frame":
            let app = try await requireApp(req)
            let win = try requireWindow(app)
            let cap = try await FrameCapture.capture(pid: app.pid, window: win)
            recordFrame(pid: app.pid, size: CGSize(width: cap.width, height: cap.height), window: cap.window)
            await ShareIndicator.shared.show(pid: app.pid, window: cap.window.id, replace: true)
            return [
                "png": cap.pngBase64,
                "width": cap.width,
                "height": cap.height,
                "scale": cap.scale,
                "window": windowDict(cap.window),
            ]
        case "hash":
            let app = try await requireApp(req)
            let win = try requireWindow(app)
            let h = try await FrameCapture.hash(pid: app.pid, window: win)
            return ["hash": h]
        case "window":
            let app = try await requireApp(req)
            let win = try requireWindow(app)
            return [
                "x": Double(win.frame.origin.x),
                "y": Double(win.frame.origin.y),
                "width": Double(win.frame.width),
                "height": Double(win.frame.height),
                "windowId": Int(win.id),
            ]
        case "element":
            let app = try await requireApp(req)
            if let idx = intVal(req["index"]) {
                let pt = try AXActions.centre(pid: app.pid, index: idx, store: axStore)
                return ["x": pt.x, "y": pt.y, "label": pt.label]
            }
            if let want = req["want"] as? [String: Any] {
                let pt = try AXActions.centre(pid: app.pid, wantID: want["id"] as? String, wantText: want["text"] as? String, store: axStore)
                return ["x": pt.x, "y": pt.y, "label": pt.label]
            }
            throw NativeError.invalidArgs("element requires index or want")
        case "click":
            let app = try await requireApp(req)
            let button = (req["button"] as? String) ?? "left"
            let count = intVal(req["count"]) ?? 1
            let holdMs = min(max(intVal(req["hold_ms"]) ?? 22, 0), 5000)
            let mods = req["modifiers"] as? [String]
            if let idx = intVal(req["target"]) {
                if try AXActions.clickElement(pid: app.pid, index: idx, button: button, count: count, store: axStore) {
                    return [:]
                }
                let pt = try AXActions.centre(pid: app.pid, index: idx, store: axStore)
                let (win, size) = try windowAndSize(app, req)
                let local = toFramePixels(global: CGPoint(x: pt.x, y: pt.y), windowFrame: win.frame, frameSize: size)
                try PointerLocator.shared.click(pid: app.pid, windowID: win.id, windowFrame: win.frame, frameSize: size, point: local, button: button, count: count, holdMs: holdMs, flags: WindowEventPoster.modifierFlags(mods ?? [], bundleID: app.bundleID))
                return [:]
            }
            if let pt = pointVal(req["target"]) {
                let (win, size) = try windowAndSize(app, req)
                try PointerLocator.shared.click(pid: app.pid, windowID: win.id, windowFrame: win.frame, frameSize: size, point: pt, button: button, count: count, holdMs: holdMs, flags: WindowEventPoster.modifierFlags(mods, bundleID: app.bundleID))
                return [:]
            }
            throw NativeError.invalidArgs("click target must be an element index or [x, y]")
        case "drag":
            let app = try await requireApp(req)
            guard let from = pointVal(req["from"]), let to = pointVal(req["to"]) else {
                throw NativeError.invalidArgs("drag requires from [x, y] and to [x, y]")
            }
            let (win, size) = try windowAndSize(app, req)
            try PointerLocator.shared.drag(pid: app.pid, windowID: win.id, windowFrame: win.frame, frameSize: size, from: from, to: to, flags: WindowEventPoster.modifierFlags(req["modifiers"] as? [String], bundleID: app.bundleID))
            return [:]
        case "scroll":
            let app = try await requireApp(req)
            let direction = (req["direction"] as? String) ?? "down"
            let pages = doubleVal(req["pages"]) ?? 1.0
            if let idx = intVal(req["target"]) {
                if try AXActions.scrollElement(pid: app.pid, index: idx, direction: direction, pages: pages, store: axStore) {
                    return [:]
                }
                let pt = try AXActions.centre(pid: app.pid, index: idx, store: axStore)
                let (win, size) = try windowAndSize(app, req)
                let local = toFramePixels(global: CGPoint(x: pt.x, y: pt.y), windowFrame: win.frame, frameSize: size)
                try PointerLocator.shared.scroll(pid: app.pid, windowID: win.id, windowFrame: win.frame, frameSize: size, point: local, direction: direction, pages: pages)
                return [:]
            }
            if let pt = pointVal(req["target"]) {
                let (win, size) = try windowAndSize(app, req)
                try PointerLocator.shared.scroll(pid: app.pid, windowID: win.id, windowFrame: win.frame, frameSize: size, point: pt, direction: direction, pages: pages)
                return [:]
            }
            throw NativeError.invalidArgs("scroll target must be an element index or [x, y]")
        case "type":
            let app = try await requireApp(req)
            guard let text = req["text"] as? String else {
                throw NativeError.invalidArgs("type requires text")
            }
            let prevFront = NSWorkspace.shared.frontmostApplication
            let beforeSnap = windowSnapshot(pid: app.pid)
            do {
                try TextInput.type(pid: app.pid, text: text)
            } catch NativeError.needsFocus where AppResolver.isElectron(pid: app.pid) {
                return try ElectronFocus.typeWithBriefFocus(app: app, text: text)
            }
            return handleFocusAfterInput(prev: prevFront, targetPID: app.pid, before: beforeSnap, waitMs: 60, allowNewPanel: false)
        case "key":
            let app = try await requireApp(req)
            guard let key = req["key"] as? String else {
                throw NativeError.invalidArgs("key requires key string")
            }
            let prevFront = NSWorkspace.shared.frontmostApplication
            if AppResolver.isElectron(pid: app.pid), prevFront?.processIdentifier != app.pid {
                return try ElectronFocus.keyWithBriefFocus(app: app, spec: key)
            }
            let beforeSnap = windowSnapshot(pid: app.pid)
            try KeyInput.press(pid: app.pid, spec: key)
            let hasCmd = key.lowercased().contains("super+") || key.lowercased().contains("cmd+") || key.lowercased().contains("command+")
            return handleFocusAfterInput(prev: prevFront, targetPID: app.pid, before: beforeSnap, waitMs: hasCmd ? 300 : 30, allowNewPanel: hasCmd)
        default:
            throw NativeError.invalidArgs("unknown op: \(op)")
        }
    }

    private func requireApp(_ req: [String: Any]) async throws -> ResolvedApp {
        guard let q = req["app"] as? String, !q.isEmpty else {
            throw NativeError.invalidArgs("missing app")
        }
        let app = try await AppResolver.resolve(q)
        await ShareIndicator.shared.show(pid: app.pid, window: AppResolver.mainWindow(pid: app.pid)?.id, replace: false)
        return app
    }

    private func requireWindow(_ app: ResolvedApp) throws -> WindowInfo {
        guard let win = AppResolver.mainWindow(pid: app.pid) else {
            throw NativeError.notFound("no window for \(app.name)")
        }
        return win
    }

    private func clearFrameState() { stateLock.withLock { lastFrameSize.removeAll(); lastWindow.removeAll() } }
    private func recordFrame(pid: pid_t, size: CGSize, window: WindowInfo) {
        stateLock.withLock { lastFrameSize[pid] = size; lastWindow[pid] = window }
    }

    // The window the request's pixels were measured on (AppResolver.measuredWindow).
    private func windowAndSize(_ app: ResolvedApp, _ req: [String: Any]) throws -> (WindowInfo, CGSize) {
        let s = req["size"] as? [String: Any]
        let size = doubleVal(s?["width"]).flatMap { w in doubleVal(s?["height"]).map { CGSize(width: w, height: $0) } }
        let last = stateLock.withLock { lastWindow[app.pid].flatMap { w in lastFrameSize[app.pid].map { (w, $0) } } }
        return try AppResolver.measuredWindow(pid: app.pid, name: app.name, id: intVal(req["window"]), size: size, last: last)
    }

    private func toFramePixels(global: CGPoint, windowFrame: CGRect, frameSize: CGSize) -> CGPoint {
        let sx = windowFrame.width > 0 ? frameSize.width / windowFrame.width : 1
        let sy = windowFrame.height > 0 ? frameSize.height / windowFrame.height : 1
        return CGPoint(x: (global.x - windowFrame.minX) * sx, y: (global.y - windowFrame.minY) * sy)
    }

    private func windowDict(_ w: WindowInfo) -> [String: Any] {
        [
            "x": Double(w.frame.origin.x),
            "y": Double(w.frame.origin.y),
            "width": Double(w.frame.width),
            "height": Double(w.frame.height),
            "id": Int(w.id),
        ]
    }

    private func intVal(_ v: Any?) -> Int? {
        if let i = v as? Int { return i }
        if let n = v as? NSNumber, !(v is Bool) { return n.intValue }
        return nil
    }

    private func doubleVal(_ v: Any?) -> Double? {
        if let d = v as? Double { return d }
        if let n = v as? NSNumber, !(v is Bool) { return n.doubleValue }
        return nil
    }

    private func pointVal(_ v: Any?) -> CGPoint? {
        guard let arr = v as? [Any], arr.count == 2,
              let x = doubleVal(arr[0]), let y = doubleVal(arr[1]) else { return nil }
        return CGPoint(x: x, y: y)
    }

    private struct WindowSnap {
        let normalIDs: Set<CGWindowID>   // all layer-0 windows (on- or off-screen)
        let panelIDs: Set<CGWindowID>    // on-screen floating panels/sheets (layer > 0)
        let sheets: Int
    }

    private func windowSnapshot(pid: pid_t) -> WindowSnap {
        var normalIDs = Set<CGWindowID>()
        var panelIDs = Set<CGWindowID>()
        if let list = CGWindowListCopyWindowInfo([.excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
            for entry in list {
                guard let owner = entry[kCGWindowOwnerPID as String] as? pid_t, owner == pid else { continue }
                guard let bounds = entry[kCGWindowBounds as String] as? [String: Any],
                      let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                      rect.width > 50, rect.height > 50,
                      let num = entry[kCGWindowNumber as String] as? UInt32 else { continue }
                let layer = (entry[kCGWindowLayer as String] as? Int) ?? 0
                let isOn = (entry[kCGWindowIsOnscreen as String] as? Bool) ?? false
                if layer == 0 {
                    normalIDs.insert(CGWindowID(num))
                } else if isOn && rect.width > 180 && rect.height > 60 {
                    panelIDs.insert(CGWindowID(num))
                }
            }
        }
        var sheets = 0
        if AXIsProcessTrusted(), let win = AXHelpers.mainWindowElement(pid: pid),
           let arr = AXHelpers.attr(win, "AXSheets") as? [AnyObject] {
            sheets = arr.count
        }
        return WindowSnap(normalIDs: normalIDs, panelIDs: panelIDs, sheets: sheets)
    }

    private func handleFocusAfterInput(
        prev: NSRunningApplication?, targetPID: pid_t, before: WindowSnap, waitMs: Int, allowNewPanel: Bool
    ) -> [String: Any] {
        guard let prev, prev.processIdentifier != targetPID else { return [:] }
        let deadline = Date().addingTimeInterval(Double(waitMs) / 1000.0)
        var stolen = false
        while true {
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == targetPID { stolen = true; break }
            if Date() >= deadline { break }
            usleep(15_000)
        }
        guard stolen else { return [:] }
        if allowNewPanel {
            let remaining = deadline.timeIntervalSinceNow
            if remaining > 0 { usleep(useconds_t(min(remaining, 0.3) * 1_000_000)) }
            let after = windowSnapshot(pid: targetPID)
            let openedNew = !after.normalIDs.subtracting(before.normalIDs).isEmpty
                || !after.panelIDs.subtracting(before.panelIDs).isEmpty
                || after.sheets > before.sheets
            if openedNew {
                return ["frontChanged": true, "frontChangedReason": "target opened a new window, sheet, or panel"]
            }
        }
        let prevAX = AXUIElementCreateApplication(prev.processIdentifier)
        for _ in 0..<2 {
            _ = AXUIElementSetAttributeValue(prevAX, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
            DispatchQueue.main.sync { _ = prev.activate(options: []) }
            usleep(50_000)
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == prev.processIdentifier { break }
        }
        return ["frontChanged": true, "frontChangedReason": "restored previous front app"]
    }

    private func fail(id: Any?, error: Error) -> [String: Any] {
        var out: [String: Any] = ["ok": false, "error": error.localizedDescription]
        if let id { out["id"] = id }
        return out
    }
}
