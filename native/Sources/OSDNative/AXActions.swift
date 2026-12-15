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
        let available = Set(AXHelpers.actions(el))
        if button == "right" {
            if available.contains("AXShowMenu") {
                return AXUIElementPerformAction(el, "AXShowMenu" as CFString) == .success
            }
            return false
        }
        guard count == 1 else { return false }

        let candidates = ["AXPress", "AXConfirm", "AXPick", "AXOpen"]
        for action in candidates where available.contains(action) {
            if AXUIElementPerformAction(el, action as CFString) == .success {
                return true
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
