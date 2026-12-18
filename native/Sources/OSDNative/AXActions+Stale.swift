import ApplicationServices
import Foundation
import OSDNativeSupport

// A click on a list item whose index went stale is refused (StaleItem): the text it shows now is
// not what the dump the planner read showed for that index.
extension AXActions {
    static func refuseStale(_ el: AXUIElement, index: Int, pid: pid_t, store: AXStore) throws {
        guard StaleItem.tracksValue(role: AXHelpers.str(el, kAXRoleAttribute)) else { return }
        let msg = StaleItem.refusal(index: index, dumped: store.label(pid: pid, index: index),
                                    now: AXTree.shownValue(el), inRow: inRow(el))
        if let msg { throw NativeError.invalidArgs(msg) }
    }

    /// True when a row is among the element's three nearest ancestors.
    private static func inRow(_ el: AXUIElement) -> Bool {
        var cur = el
        for _ in 0..<3 {
            guard let p = AXHelpers.attr(cur, kAXParentAttribute), CFGetTypeID(p) == AXUIElementGetTypeID() else { return false }
            cur = p as! AXUIElement
            if AXHelpers.str(cur, kAXRoleAttribute) == "AXRow" { return true }
        }
        return false
    }
}
