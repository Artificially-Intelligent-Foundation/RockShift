import Foundation

/// Roles that take typed text: a click on one of these (or on a button inside one) gives it focus.
public enum FieldRole {
    static let roles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]

    public static func isField(role: String, subrole: String) -> Bool {
        roles.contains(role) || subrole == "AXSearchField"
    }

    /// What a click still has to do after it gave a field the keyboard focus.
    public enum AfterFocus: Equatable { case done, press, pointer }

    /// A field that offers AXPress is pressed (a control that also takes focus). One that takes text
    /// (a settable value or selection) needs nothing more. One that takes neither is a control with a
    /// field's role, such as Reminders' time chip: focusable, no value, no actions; only a real pointer
    /// click opens its editor, so the click falls back to pointer input.
    public static func afterFocus(takesText: Bool, pressable: Bool) -> AfterFocus {
        if pressable { return .press }
        return takesText ? .done : .pointer
    }
}
