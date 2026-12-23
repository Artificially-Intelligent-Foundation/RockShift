import ApplicationServices
import Foundation
import OSDNativeSupport

// A click on a text field in a background app: AXPress is not a text field action and a posted
// pointer click does not move the app's keyboard focus, so the next `type` went to whatever field
// had focus before (a new Shortcuts editor's title got the text meant for its action search). The
// click therefore also makes the field the app's focused element, the AX equivalent of clicking
// into it; a click on a button inside a field (a search field's magnifier) focuses that field too.
extension AXActions {
    static func isField(_ el: AXUIElement) -> Bool {
        FieldRole.isField(role: AXHelpers.str(el, kAXRoleAttribute), subrole: AXHelpers.str(el, kAXSubroleAttribute))
    }

    /// Focuses `el` when it is a text field, else its parent when that is one. Returns which one was
    /// focused: `.selfField`, `.parentField`, or `.none`.
    enum FieldFocus { case selfField, parentField, none }

    static func focusField(_ el: AXUIElement) -> FieldFocus {
        if isField(el) { return takeFocus(el) ? .selfField : .none }
        if let p = AXHelpers.attr(el, kAXParentAttribute), CFGetTypeID(p) == AXUIElementGetTypeID() {
            let parent = p as! AXUIElement
            if isField(parent), takeFocus(parent) { return .parentField }
        }
        return .none
    }

    /// Whether typed text can land in `el`: its value or its selected text is settable.
    static func takesText(_ el: AXUIElement) -> Bool {
        for attr in [kAXValueAttribute, kAXSelectedTextAttribute] {
            var settable = DarwinBoolean(false)
            if AXUIElementIsAttributeSettable(el, attr as CFString, &settable) == .success, settable.boolValue { return true }
        }
        return false
    }

    /// Sets AXFocused and reads it back. Finder's file name fields answer success to the write and
    /// stay unfocused (they edit only after Return); such a click must select the item instead.
    private static func takeFocus(_ el: AXUIElement) -> Bool {
        guard AXUIElementSetAttributeValue(el, kAXFocusedAttribute as CFString, kCFBooleanTrue) == .success else { return false }
        // Some apps move the focus a moment after the write: allow about 100 ms.
        for _ in 0..<5 {
            if AXHelpers.bool(el, kAXFocusedAttribute) != false { return true }
            usleep(20_000)
        }
        return false
    }
}
