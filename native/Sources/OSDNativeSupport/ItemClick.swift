import Foundation

/// What a click on a list item's part means. In a file list (Finder's list view) a name is a text
/// field that takes no keyboard focus and whose only actions are Open and Show Menu: a click that
/// fell through to the press actions performed AXOpen, a double click's job, and never selected the
/// row, so the Return that starts a rename went nowhere. A single click on a label, an icon or such
/// a name field inside a row selects that row; AXOpen runs only for a double click.
public enum ItemClick {
    /// True when a single click on an element of `role` inside a row stands for selecting the row.
    /// `focusable`: the element took keyboard focus (an editable field), so the click was its own.
    public static func selectsRow(role: String, focusable: Bool) -> Bool {
        switch role {
        case "AXStaticText", "AXImage": return true
        case "AXTextField": return !focusable
        default: return false
        }
    }

    /// AX actions a click of `count` may perform on an element, in order of preference.
    public static func actions(count: Int) -> [String] {
        switch count {
        case 1: return ["AXPress", "AXConfirm", "AXPick"]
        case 2: return ["AXOpen"]
        default: return []
        }
    }
}
