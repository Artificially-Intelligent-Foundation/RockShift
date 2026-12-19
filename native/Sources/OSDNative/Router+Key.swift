import AppKit
import Foundation

// The "key" op: one key or chord, pressed `repeat` times (1-200) in one call. Repeated keys step
// video frames, list rows or pages; one call with a short gap per press keeps 30 presses under a
// second (each separate op costs a focus check and a window snapshot, about 0.13 s). The reply's
// "pressed" says how many were pressed; a helper before this field pressed once and said nothing.
extension Router {
    func keyOp(app: ResolvedApp, req: [String: Any]) throws -> [String: Any] {
        guard let key = req["key"] as? String else {
            throw NativeError.invalidArgs("key requires key string")
        }
        let times = max(1, min(200, (req["repeat"] as? NSNumber)?.intValue ?? 1))
        let inactive = NSWorkspace.shared.frontmostApplication?.processIdentifier != app.pid
        if inactive && (AppResolver.isElectron(pid: app.pid) || KeyInput.needsBriefFocusForMenuShortcut(pid: app.pid, spec: key)) {
            // One press per brief focus take: the caller presses the rest one by one.
            var out = try inputGate.exclusive { try ElectronFocus.keyWithBriefFocus(app: app, spec: key) }
            out["pressed"] = 1
            return out
        }
        return try inputGate.shared { try gestures.with(app.pid) {
            let prevFront = NSWorkspace.shared.frontmostApplication
            let beforeSnap = windowSnapshot(pid: app.pid)
            let lower = key.lowercased()
            if times == 1, inactive, (lower == "return" || lower == "enter"), TextInput.confirmSingleLine(pid: app.pid) {
                return ["pressed": 1]
            }
            for i in 0..<times {
                if i > 0 { usleep(10_000) }
                try KeyInput.press(pid: app.pid, spec: key)
            }
            let hasCmd = lower.contains("super+") || lower.contains("cmd+") || lower.contains("command+")
            var out = handleFocusAfterInput(prev: prevFront, targetPID: app.pid, before: beforeSnap, waitMs: hasCmd ? 300 : 30, allowNewPanel: hasCmd)
            out["pressed"] = times
            return out
        } }
    }
}
