import AppKit
import ApplicationServices
import OSDNativeSupport

extension TextInput {
    /// Text typed while the app's keyboard focus is on a list goes nowhere useful (ListTyping). A
    /// Return sent just before opens Finder's name editor a moment later, so the focus gets about
    /// 600 ms to move to a field before the text is refused.
    static func refuseListFocus(pid: pid_t) throws {
        let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "the app"
        var msg: String?
        for _ in 0..<12 {
            guard let f = focusedElement(pid: pid) else { return }
            msg = ListTyping.refusal(focusedRole: AXHelpers.str(f, kAXRoleAttribute), app: name)
            if msg == nil { return }
            usleep(50_000)
        }
        if let msg { throw NativeError.invalidArgs(msg) }
    }

    /// A whole file name typed over a selected stem replaces the whole name (NameSelection).
    static func selectWholeName(pid: pid_t, text: String) {
        guard let f = focusedElement(pid: pid), AXHelpers.str(f, kAXRoleAttribute) == "AXTextField" else { return }
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(f, kAXSelectedTextRangeAttribute as CFString, &raw) == .success,
              let r = raw, CFGetTypeID(r) == AXValueGetTypeID() else { return }
        var range = CFRange()
        guard AXValueGetValue(r as! AXValue, .cfRange, &range) else { return }
        let value = AXHelpers.str(f, kAXValueAttribute)
        guard NameSelection.selectWhole(value: value, selectedLocation: range.location, selectedLength: range.length, typed: text) else { return }
        var whole = CFRange(location: 0, length: (value as NSString).length)
        if let v = AXValueCreate(.cfRange, &whole) {
            _ = AXUIElementSetAttributeValue(f, kAXSelectedTextRangeAttribute as CFString, v)
        }
    }

    private static func focusedElement(pid: pid_t) -> AXUIElement? {
        guard let f = AXHelpers.attr(AXUIElementCreateApplication(pid), kAXFocusedUIElementAttribute),
              CFGetTypeID(f) == AXUIElementGetTypeID() else { return nil }
        return (f as! AXUIElement)
    }
}
