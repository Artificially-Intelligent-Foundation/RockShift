import CoreGraphics
import Foundation
import OSDNativeSupport

/// Background scroll wheel delivery over the SkyLight route (`SLEventPostToPid` + window-local
/// location + per-process activation record), for surfaces that expose no `AXScrollArea` or
/// scrollbar (WKWebView, Tauri, Electron webviews, Catalyst lists). Leaves the frontmost app,
/// key window and real pointer untouched.
enum SkyLightScroll {
    private static let moveSettleUs: useconds_t = 15_000
    private static let tickDelayUs: useconds_t = 12_000

    /// Posts a directional pixel-scroll sequence to `(global, local)` in `windowID` of `pid`.
    /// Returns false if SkyLight is unavailable or event construction fails.
    static func scroll(
        pid: pid_t,
        windowID: CGWindowID,
        global: CGPoint,
        local: CGPoint,
        direction: String,
        pages: Double
    ) -> Bool {
        guard SkyLight.available else { return false }
        let ticks = ScrollDelta.plan(direction: direction, pages: pages)
        guard !ticks.isEmpty else { return false }

        let activated = SkyLight.postActivation(pid: pid, windowID: windowID, active: true)
        usleep(30_000)
        defer { if activated { SkyLight.postActivation(pid: pid, windowID: windowID, active: false) } }

        let source = CGEventSource(stateID: .hidSystemState)
        if let mv = CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: global, mouseButton: .left) {
            stamp(mv, pid: pid, windowID: windowID, local: local)
            SkyLight.post(mv, to: pid, keyboard: false)
            usleep(moveSettleUs)
        }

        for (idx, tick) in ticks.enumerated() {
            guard let ev = CGEvent(
                scrollWheelEvent2Source: source,
                units: .pixel,
                wheelCount: 2,
                wheel1: tick.dy,
                wheel2: tick.dx,
                wheel3: 0
            ) else {
                return idx > 0
            }
            ev.location = global
            stamp(ev, pid: pid, windowID: windowID, local: local)
            SkyLight.post(ev, to: pid, keyboard: false)
            if idx + 1 < ticks.count { usleep(tickDelayUs) }
        }
        return true
    }

    private static func stamp(_ ev: CGEvent, pid: pid_t, windowID: CGWindowID, local: CGPoint) {
        set(ev, 40, Int64(pid))
        set(ev, 51, Int64(windowID))
        set(ev, 91, Int64(windowID))
        set(ev, 92, Int64(windowID))
        SkyLight.setWindowLocation(ev, local)
    }

    private static func set(_ ev: CGEvent, _ field: UInt32, _ value: Int64) {
        ev.setIntegerValueField(unsafeBitCast(field, to: CGEventField.self), value: value)
    }
}
