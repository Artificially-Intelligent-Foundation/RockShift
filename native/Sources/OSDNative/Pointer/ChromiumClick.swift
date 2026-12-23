import CoreGraphics
import Foundation

/// Background left click into a Chromium view (Electron apps) on the SkyLight route, without
/// moving the pointer or changing the front app. A plain window-targeted click is dropped by an
/// inactive Chromium view, so the sequence is (after trycua/cua, see NOTICE.md):
///
/// 1. an AppKit application-activated record for the target window, to that process only;
/// 2. a stamped `mouseMoved` at the target, so the view updates its cursor state;
/// 3. a primer down/up at (-1, -1), which opens Chromium's user-activation gate without
///    hitting any element;
/// 4. the target down/up pair(s), then the application-deactivated record.
///
/// Every event carries the target pid in field 40 (Chromium's synthetic-event filter), the window
/// in fields 51, 91 and 92, one click-group id in field 58, and the window-local point as its
/// window location, as WindowServer stamps a real click on macOS 27.
enum ChromiumClick {
    private static let moveSettleMs: UInt32 = 15
    private static let primerGapMs: UInt32 = 100
    private static let doubleGapMs: UInt32 = 80

    private struct Step {
        let type: CGEventType
        let offscreen: Bool
        let clickState: Int64
        let phase: Int64
        let delayMs: UInt32
    }

    /// Posts the sequence; false when the SkyLight route is unavailable (nothing was posted).
    static func click(pid: pid_t, windowID: CGWindowID, global: CGPoint, local: CGPoint, count: Int) -> Bool {
        guard SkyLight.available else { return false }
        let activated = SkyLight.postActivation(pid: pid, windowID: windowID, active: true)
        usleep(50_000)
        defer { if activated { SkyLight.postActivation(pid: pid, windowID: windowID, active: false) } }

        let source = CGEventSource(stateID: .hidSystemState)
        let group = Int64(DispatchTime.now().uptimeNanoseconds % 1_000_000_000)
        for step in plan(count: count) {
            let at = step.offscreen ? CGPoint(x: -1, y: -1) : global
            guard let ev = CGEvent(mouseEventSource: source, mouseType: step.type, mouseCursorPosition: at, mouseButton: .left) else {
                return false
            }
            set(ev, 0, step.phase)
            set(ev, 1, step.clickState)
            set(ev, 3, 0)
            set(ev, 7, 3)
            set(ev, 40, Int64(pid))
            set(ev, 51, Int64(windowID))
            set(ev, 91, Int64(windowID))
            set(ev, 92, Int64(windowID))
            set(ev, 58, group)
            ev.flags = []
            SkyLight.setWindowLocation(ev, step.offscreen ? CGPoint(x: -1, y: -1) : local)
            SkyLight.post(ev, to: pid, keyboard: false)
            if step.delayMs > 0 { usleep(step.delayMs * 1000) }
        }
        return true
    }

    private static func plan(count: Int) -> [Step] {
        var steps = [
            Step(type: .mouseMoved, offscreen: false, clickState: 0, phase: 2, delayMs: moveSettleMs),
            Step(type: .leftMouseDown, offscreen: true, clickState: 1, phase: 1, delayMs: 1),
            Step(type: .leftMouseUp, offscreen: true, clickState: 1, phase: 2, delayMs: primerGapMs),
        ]
        let pairs = min(max(count, 1), 2)
        for i in 1...pairs {
            steps.append(Step(type: .leftMouseDown, offscreen: false, clickState: Int64(i), phase: 3, delayMs: 1))
            steps.append(Step(type: .leftMouseUp, offscreen: false, clickState: Int64(i), phase: 3, delayMs: i < pairs ? doubleGapMs : 0))
        }
        return steps
    }

    private static func set(_ ev: CGEvent, _ field: UInt32, _ value: Int64) {
        ev.setIntegerValueField(unsafeBitCast(field, to: CGEventField.self), value: value)
    }
}
