import Foundation

/// A list item whose element index went stale. Element indices stay valid until the next AX dump,
/// but a list re-sorts under them: after a rename, Finder's row that held "IMG_0413.jpg" showed
/// "trip-1.jpg", and a planner that clicked its old index renamed the wrong file. A text element
/// inside a list row remembers the value it showed when dumped; a click on it whose value changed
/// since is refused, so the planner observes again instead of acting on another item.
public enum StaleItem {
    /// Roles whose value names a list item (a file name field, a row label).
    public static func tracksValue(role: String) -> Bool { role == "AXTextField" || role == "AXStaticText" }

    /// The refusal for element `index`, or nil when it still shows what the dump showed.
    /// `inRow`: the element sits inside a list row (only items re-sort).
    public static func refusal(index: Int, dumped: String?, now: String, inRow: Bool) -> String? {
        guard inRow, let dumped, !dumped.isEmpty, dumped != now else { return nil }
        return "element \(index) changed since the last observe: it showed \"\(dumped)\", now \"\(now)\" " +
            "(the list re-sorted or the item was renamed). Nothing was clicked: observe again and use the new index."
    }
}
