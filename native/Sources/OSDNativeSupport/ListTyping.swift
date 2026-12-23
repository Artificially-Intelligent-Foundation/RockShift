import Foundation

/// Typing with the keyboard focus on a list. A background Finder that has a file selected keeps the
/// focus on its list view: typed text never edits the name there, it only jumps to the item whose
/// name starts with those letters (type-select), and the tool answered "typed". So text typed while
/// a list, not a text field, holds the focus is refused with what to do instead. Tables are left
/// out: a spreadsheet takes typed text into its selected cell.
public enum ListTyping {
    static let listRoles: Set<String> = ["AXOutline", "AXList", "AXBrowser"]

    /// The refusal when `focusedRole` (the app's focused element) is a list, else nil.
    public static func refusal(focusedRole: String, app: String) -> String? {
        guard listRoles.contains(focusedRole) else { return nil }
        return "nothing was typed: \(app)'s keyboard focus is on a list, not a text field, and typing there only jumps to an item by its name. "
            + "To edit an item's name, select it and press Return first, then type; to type into a field, click the field."
    }
}
