import ApplicationServices
import CoreGraphics
import Foundation

struct ElementPoint {
    let x: Double
    let y: Double
    let label: String
}

enum AXActions {
    /// Perform an AX click action on a cached element index.
    /// Returns true if an AX action succeeded; false if the caller should fall back to coordinate pointer input.
    static func clickElement(pid: pid_t, index: Int, button: String, count: Int, store: AXStore) throws -> Bool {
        guard AXIsProcessTrusted() else {
            throw NativeError.permission("accessibility")
        }
        guard let el = store.element(pid: pid, index: index) else {
            throw NativeError.notFound("element index \(index) not in last ax snapshot")
        }
        try MenuGuard.refuseMenuTitle(el)
        let available = Set(AXHelpers.actions(el))
        if button == "right" {
            if available.contains("AXShowMenu") {
                guard AXUIElementPerformAction(el, "AXShowMenu" as CFString) == .success else { return false }
                MenuGuard.opened(el, pid: pid)
                return true
            }
            return false
        }
        guard count == 1 else { return false }

        if isRowOrSelectableCell(el) {
            if trySelectRow(el, available: available) {
                return true
            }
            // Fall back to coordinate pointer click (nsevent-win) at the element centre.
            return false
        }

        let candidates = ["AXPress", "AXConfirm", "AXPick", "AXOpen"]
        for action in candidates where available.contains(action) {
            if AXUIElementPerformAction(el, action as CFString) == .success {
                MenuGuard.opened(el, pid: pid) // a pop-up or menu button opens its menu
                return true
            }
        }
        return false
    }

    private static func isRowOrSelectableCell(_ el: AXUIElement) -> Bool {
        let role = AXHelpers.str(el, kAXRoleAttribute)
        if role == "AXRow" || role == "AXCell" || role == "AXGenericElement" {
            return true
        }
        let roleDesc = AXHelpers.str(el, kAXRoleDescriptionAttribute).lowercased()
        if roleDesc == "row" || roleDesc == "cell" || roleDesc == "generic element" {
            return true
        }
        if let parent = AXHelpers.attr(el, kAXParentAttribute) {
            let pRole = AXHelpers.str(parent as! AXUIElement, kAXRoleAttribute)
            if pRole == "AXTable" || pRole == "AXOutline" || pRole == "AXList" || pRole == "AXCollection" {
                return true
            }
        }
        return false
    }

    private static func isRowSelected(_ el: AXUIElement) -> Bool {
        if AXHelpers.bool(el, kAXSelectedAttribute) == true { return true }
        let val = AXHelpers.str(el, kAXValueAttribute).lowercased()
        return val.hasPrefix("selected")
    }

    private static func trySelectRow(_ el: AXUIElement, available: Set<String>) -> Bool {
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

    /// Perform an AX scroll action on a cached element index (or its nearest scrollable ancestor).
    /// Returns true if an AX scroll action succeeded; false if the caller should fall back to coordinate pointer input.
    static func scrollElement(pid: pid_t, index: Int, direction: String, pages: Double, store: AXStore) throws -> Bool {
        guard AXIsProcessTrusted() else {
            throw NativeError.permission("accessibility")
        }
        guard let el = store.element(pid: pid, index: index) else {
            throw NativeError.notFound("element index \(index) not in last ax snapshot")
        }
        let actionNames: [String]
        switch direction.lowercased() {
        case "up": actionNames = ["AXScrollUpByPage", "AXDecrement"]
        case "down": actionNames = ["AXScrollDownByPage", "AXIncrement"]
        case "left": actionNames = ["AXScrollLeftByPage", "AXDecrement"]
        case "right": actionNames = ["AXScrollRightByPage", "AXIncrement"]
        default: throw NativeError.invalidArgs("unsupported scroll direction: \(direction)")
        }

        let steps = max(1, Int(pages.rounded()))
        let isVertical = (direction.lowercased() == "up" || direction.lowercased() == "down")
        let delta = (direction.lowercased() == "down" || direction.lowercased() == "right") ? 0.25 * pages : -0.25 * pages
        var cur: AXUIElement? = el
        var depth = 0
        while let node = cur, depth < 8 {
            let available = Set(AXHelpers.actions(node))
            for action in actionNames where available.contains(action) {
                var ok = false
                for _ in 0..<steps {
                    if AXUIElementPerformAction(node, action as CFString) == .success {
                        ok = true
                    }
                }
                if ok { return true }
            }
            // Fallback for AXScrollArea: adjust its scroll bar's AXValue directly.
            let barAttr = isVertical ? kAXVerticalScrollBarAttribute : kAXHorizontalScrollBarAttribute
            if let barObj = AXHelpers.attr(node, barAttr) {
                let bar = barObj as! AXUIElement
                if let curNum = AXHelpers.attr(bar, kAXValueAttribute) as? NSNumber {
                    let next = min(1.0, max(0.0, curNum.doubleValue + delta))
                    if AXUIElementSetAttributeValue(bar, kAXValueAttribute as CFString, NSNumber(value: next)) == .success {
                        return true
                    }
                }
            }
            cur = AXHelpers.attr(node, kAXParentAttribute).map { $0 as! AXUIElement }
            depth += 1
        }
        return false
    }

    /// Global screen point centre of a cached element index.
    static func centre(pid: pid_t, index: Int, store: AXStore) throws -> ElementPoint {
        guard AXIsProcessTrusted() else {
            throw NativeError.permission("accessibility")
        }
        guard let el = store.element(pid: pid, index: index) else {
            throw NativeError.notFound("element index \(index) not in last ax snapshot")
        }
        guard let rect = AXHelpers.frame(el) else {
            throw NativeError.notFound("element \(index) has no position/size")
        }
        let label = labelOf(el)
        return ElementPoint(x: Double(rect.midX), y: Double(rect.midY), label: label)
    }

    /// Global screen point centre matching `want = { id?, text? }`.
    static func centre(pid: pid_t, wantID: String?, wantText: String?, store: AXStore) throws -> ElementPoint {
        guard AXIsProcessTrusted() else {
            throw NativeError.permission("accessibility")
        }
        let cached = store.allElements(pid: pid)
        if !cached.isEmpty {
            if let found = matchIn(elements: Array(cached.values), wantID: wantID, wantText: wantText) {
                return found
            }
        }
        // Fallback: live BFS over the app's main window.
        guard let win = AXHelpers.mainWindowElement(pid: pid) else {
            throw NativeError.notFound("no accessible window")
        }
        var queue: [(AXUIElement, Int)] = [(win, 0)]
        var visited = 0
        var best: (Int, ElementPoint)?
        while !queue.isEmpty && visited < 600 {
            let (el, d) = queue.removeFirst()
            visited += 1
            if let (score, pt) = scoreElement(el, wantID: wantID, wantText: wantText) {
                if best == nil || score > best!.0 { best = (score, pt) }
                if score == 3 { break }
            }
            if d < 14 {
                for c in AXHelpers.children(el) { queue.append((c, d + 1)) }
            }
        }
        guard let hit = best?.1 else {
            throw NativeError.notFound("element not found")
        }
        return hit
    }

    private static func matchIn(elements: [AXUIElement], wantID: String?, wantText: String?) -> ElementPoint? {
        var best: (Int, ElementPoint)?
        for el in elements {
            if let (score, pt) = scoreElement(el, wantID: wantID, wantText: wantText) {
                if best == nil || score > best!.0 { best = (score, pt) }
                if score == 3 { break }
            }
        }
        return best?.1
    }

    private static func scoreElement(_ el: AXUIElement, wantID: String?, wantText: String?) -> (Int, ElementPoint)? {
        let id = AXHelpers.str(el, kAXIdentifierAttribute)
        let desc = AXHelpers.str(el, kAXDescriptionAttribute)
        let title = AXHelpers.str(el, kAXTitleAttribute)
        let score: Int
        if let wantID, !wantID.isEmpty, id == wantID {
            score = 3
        } else if let wantText, !wantText.isEmpty, (desc == wantText || title == wantText) {
            score = 2
        } else if let wantText, !wantText.isEmpty, desc.hasPrefix(wantText) || title.hasPrefix(wantText) {
            // A label that carries a value after a fixed key ("totalProgress|00:02:17:01").
            score = 1
        } else {
            return nil
        }
        guard let rect = AXHelpers.frame(el) else { return nil }
        return (score, ElementPoint(x: Double(rect.midX), y: Double(rect.midY), label: labelOf(el)))
    }

    private static func labelOf(_ el: AXUIElement) -> String {
        let desc = AXHelpers.str(el, kAXDescriptionAttribute)
        if !desc.isEmpty { return desc }
        let title = AXHelpers.str(el, kAXTitleAttribute)
        if !title.isEmpty { return title }
        return AXHelpers.str(el, kAXIdentifierAttribute)
    }
}
