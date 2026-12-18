import ApplicationServices
import Foundation
import OSDNativeSupport

// Selecting a list row by AX: a click on a row, or on a part of a row that stands for it, selects
// that row without the pointer (a background pointer click may leave the old row selected, and the
// Return that starts a rename then renames that one again).
extension AXActions {
    /// A cell of a list row stands for its row (ItemClick.cellStandsForRow): its row is selected.
    /// nil when `el` is not such a cell; false when the row could not be selected by AX.
    static func selectCellRow(_ el: AXUIElement) -> Bool? {
        guard let row = parent(of: el), let list = parent(of: row) else { return nil }
        guard ItemClick.cellStandsForRow(role: AXHelpers.str(el, kAXRoleAttribute),
                                         parentRole: AXHelpers.str(row, kAXRoleAttribute),
                                         rowsSettable: settable(list, kAXSelectedRowsAttribute),
                                         cellsSettable: settable(list, "AXSelectedCells")) else { return nil }
        return trySelectRow(row, available: Set(AXHelpers.actions(row)))
    }

    private static func parent(of el: AXUIElement) -> AXUIElement? {
        guard let p = AXHelpers.attr(el, kAXParentAttribute), CFGetTypeID(p) == AXUIElementGetTypeID() else { return nil }
        return (p as! AXUIElement)
    }

    private static func settable(_ el: AXUIElement, _ name: String) -> Bool {
        var ok = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(el, name as CFString, &ok) == .success && ok.boolValue
    }

    static func isRowSelected(_ el: AXUIElement) -> Bool {
        if AXHelpers.bool(el, kAXSelectedAttribute) == true { return true }
        let val = AXHelpers.str(el, kAXValueAttribute).lowercased()
        return val.hasPrefix("selected")
    }

    static func trySelectRow(_ el: AXUIElement, available: Set<String>) -> Bool {
        var settable = DarwinBoolean(false)
        if AXUIElementIsAttributeSettable(el, kAXSelectedAttribute as CFString, &settable) == .success,
           settable.boolValue {
            if AXUIElementSetAttributeValue(el, kAXSelectedAttribute as CFString, kCFBooleanTrue) == .success {
                usleep(40_000)
                if isRowSelected(el) { return true }
            }
        }
        if let parentObj = AXHelpers.attr(el, kAXParentAttribute) {
            let parent = parentObj as! AXUIElement
            var rowsSettable = DarwinBoolean(false)
            if AXUIElementIsAttributeSettable(parent, kAXSelectedRowsAttribute as CFString, &rowsSettable) == .success,
               rowsSettable.boolValue {
                if AXUIElementSetAttributeValue(parent, kAXSelectedRowsAttribute as CFString, [el] as CFArray) == .success {
                    usleep(40_000)
                    if isRowSelected(el) { return true }
                }
            }
        }
        if available.contains("AXScrollToVisible") {
            _ = AXUIElementPerformAction(el, "AXScrollToVisible" as CFString)
            usleep(40_000)
        }
        for action in ["AXPress", "AXConfirm", "AXPick"] where available.contains(action) {
            if AXUIElementPerformAction(el, action as CFString) == .success {
                usleep(80_000)
                if isRowSelected(el) { return true }
            }
        }
        return false
    }
}
