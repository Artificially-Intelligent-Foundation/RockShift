import AppKit
import ApplicationServices
// Prints the front app, its AX focused window and focused element, and the pointer: a read-only oracle.
let front = NSWorkspace.shared.frontmostApplication!
let app = AXUIElementCreateApplication(front.processIdentifier)
func attr(_ e: AXUIElement, _ a: String) -> AnyObject? { var v: AnyObject?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil }
let win = attr(app, kAXFocusedWindowAttribute).map { $0 as! AXUIElement }
let el = attr(app, kAXFocusedUIElementAttribute).map { $0 as! AXUIElement }
let p = CGEvent(source: nil)!.location
let out: [String: Any] = ["trusted": AXIsProcessTrusted(), "front": front.bundleIdentifier ?? "", "frontPid": front.processIdentifier,
  "focusedWindow": win.flatMap { attr($0, kAXTitleAttribute) as? String } ?? NSNull(),
  "focusedRole": el.flatMap { attr($0, kAXRoleAttribute) as? String } ?? NSNull(),
  "pointer": [p.x, p.y]]
print(String(data: try! JSONSerialization.data(withJSONObject: out), encoding: .utf8)!)
