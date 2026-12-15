import ApplicationServices
import Foundation

final class AXStore {
    private let lock = NSLock()
    private var byPID: [pid_t: [Int: AXUIElement]] = [:]

    func set(pid: pid_t, elements: [Int: AXUIElement]) { lock.withLock { byPID[pid] = elements } }
    func element(pid: pid_t, index: Int) -> AXUIElement? { lock.withLock { byPID[pid]?[index] } }
    func allElements(pid: pid_t) -> [Int: AXUIElement] { lock.withLock { byPID[pid] ?? [:] } }
    func clear(pid: pid_t? = nil) {
        lock.withLock { if let pid { byPID.removeValue(forKey: pid) } else { byPID.removeAll() } }
    }
}

enum AXHelpers {
    /// Enable Chromium/Electron accessibility tree on demand (`AXManualAccessibility` + `AXEnhancedUserInterface`)
    /// and wait briefly for `AXWebArea` to appear if the tree is not yet populated.
    static func enableManualAccessibilityIfNeeded(pid: pid_t) {
        guard AppResolver.isElectron(pid: pid), !hasWebArea(pid: pid) else { return }
        let appEl = AXUIElementCreateApplication(pid)
        _ = AXUIElementSetAttributeValue(appEl, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        _ = AXUIElementSetAttributeValue(appEl, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        let deadline = Date().addingTimeInterval(0.8)
        while Date() < deadline {
            if hasWebArea(pid: pid) { break }
            usleep(50_000)
        }
    }

    private static func hasWebArea(pid: pid_t) -> Bool {
        guard let win = mainWindowElement(pid: pid) else { return false }
        var queue: [(AXUIElement, Int)] = [(win, 0)], visited = 0
        while !queue.isEmpty && visited < 40 {
            let (el, d) = queue.removeFirst(); visited += 1
            if str(el, kAXRoleAttribute) == "AXWebArea" { return true }
            if d < 6 { queue.append(contentsOf: children(el).map { ($0, d + 1) }) }
        }
        return false
    }

    static func attr(_ el: AXUIElement, _ name: String) -> AnyObject? {
        var ref: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(el, name as CFString, &ref)
        guard err == .success, let val = ref else { return nil }
        return val
    }

    static func str(_ el: AXUIElement, _ name: String) -> String {
        guard let v = attr(el, name) else { return "" }
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return ""
    }

    static func bool(_ el: AXUIElement, _ name: String) -> Bool? {
        guard let v = attr(el, name) else { return nil }
        if let b = v as? Bool { return b }
        if let n = v as? NSNumber { return n.boolValue }
        return nil
    }

    static func children(_ el: AXUIElement) -> [AXUIElement] {
        (attr(el, kAXChildrenAttribute) as? [AXUIElement]) ?? []
    }

    static func actions(_ el: AXUIElement) -> [String] {
        var ref: CFArray?
        guard AXUIElementCopyActionNames(el, &ref) == .success, let arr = ref as? [String] else {
            return []
        }
        return arr
    }

    static func frame(_ el: AXUIElement) -> CGRect? {
        guard let posVal = attr(el, kAXPositionAttribute),
              let sizeVal = attr(el, kAXSizeAttribute),
              CFGetTypeID(posVal) == AXValueGetTypeID(),
              CFGetTypeID(sizeVal) == AXValueGetTypeID() else { return nil }
        var pos = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(posVal as! AXValue, .cgPoint, &pos),
              AXValueGetValue(sizeVal as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: pos, size: size)
    }

    static func mainWindowElement(pid: pid_t) -> AXUIElement? {
        let appEl = AXUIElementCreateApplication(pid)
        if let main = attr(appEl, kAXMainWindowAttribute) { return (main as! AXUIElement) }
        if let focused = attr(appEl, kAXFocusedWindowAttribute) { return (focused as! AXUIElement) }
        if let wins = attr(appEl, kAXWindowsAttribute) as? [AXUIElement], let first = wins.first {
            return first
        }
        return nil
    }
}

enum AXTree {
    private static let maxNodes = 1500
    private static let maxDepth = 24
    private static let primaryActions: Set<String> = [
        "AXPress", "AXConfirm", "AXShowDefaultUI", "AXShowAlternateUI", "AXPick",
    ]

    /// Snapshot the main window and menu bar of `app` in the contract's AX text format.
    static func dump(app: ResolvedApp, store: AXStore) throws -> String {
        guard AXIsProcessTrusted() else {
            throw NativeError.permission("accessibility")
        }
        AXHelpers.enableManualAccessibilityIfNeeded(pid: app.pid)
        let appEl = AXUIElementCreateApplication(app.pid)
        guard let winEl = AXHelpers.mainWindowElement(pid: app.pid) else {
            throw NativeError.notFound("no accessible window for \(app.name)")
        }

        let winTitle = clean(AXHelpers.str(winEl, kAXTitleAttribute))
        var lines: [String] = ["Window: \"\(winTitle)\", App: \(app.name)."]
        var map: [Int: AXUIElement] = [:]
        var nextIndex = 0

        walk(winEl, depth: 0, lines: &lines, map: &map, nextIndex: &nextIndex)

        if let menuBar = AXHelpers.attr(appEl, kAXMenuBarAttribute) {
            let mb = menuBar as! AXUIElement
            let mbIdx = nextIndex; nextIndex += 1
            map[mbIdx] = mb
            lines.append("\(mbIdx) menu bar")
            for item in AXHelpers.children(mb) {
                let title = clean(AXHelpers.str(item, kAXTitleAttribute))
                if title.isEmpty || title == "Apple" { continue }
                let idx = nextIndex; nextIndex += 1
                map[idx] = item
                lines.append("\t\(idx) \(title)")
            }
        }

        store.set(pid: app.pid, elements: map)
        return lines.joined(separator: "\n")
    }

    private static func walk(
        _ el: AXUIElement,
        depth: Int,
        lines: inout [String],
        map: inout [Int: AXUIElement],
        nextIndex: inout Int
    ) {
        if nextIndex >= maxNodes || depth > maxDepth { return }
        let kids = AXHelpers.children(el)
        if depth > 0 && isEmptyWrapper(el) && !kids.isEmpty {
            for child in kids {
                if nextIndex >= maxNodes { break }
                walk(child, depth: depth, lines: &lines, map: &map, nextIndex: &nextIndex)
            }
            return
        }

        let idx = nextIndex; nextIndex += 1
        map[idx] = el

        let indent = String(repeating: "\t", count: depth)
        lines.append("\(indent)\(idx) \(formatElement(el))")

        for child in kids {
            if nextIndex >= maxNodes { break }
            walk(child, depth: depth + 1, lines: &lines, map: &map, nextIndex: &nextIndex)
        }
    }

    private static func isEmptyWrapper(_ el: AXUIElement) -> Bool {
        let role = AXHelpers.str(el, kAXRoleAttribute)
        guard role == "AXGroup" else { return false }
        return clean(AXHelpers.str(el, kAXTitleAttribute)).isEmpty
            && clean(AXHelpers.str(el, kAXDescriptionAttribute)).isEmpty
            && clean(AXHelpers.str(el, kAXIdentifierAttribute)).isEmpty
            && clean(AXHelpers.str(el, kAXHelpAttribute)).isEmpty
            && formatValue(el, role: role).isEmpty
            && secondaryActions(el).isEmpty
    }

    private static func normalizeRoleDesc(_ raw: String, role: String) -> String {
        switch raw {
        case "group", "collection": return "container"
        case "generic element": return "element"
        case "": return humanizeRole(role)
        default: return raw
        }
    }

    private static func formatElement(_ el: AXUIElement) -> String {
        let role = AXHelpers.str(el, kAXRoleAttribute)
        let roleDesc = normalizeRoleDesc(AXHelpers.str(el, kAXRoleDescriptionAttribute).lowercased(), role: role)
        var title = clean(AXHelpers.str(el, kAXTitleAttribute))
        var desc = clean(AXHelpers.str(el, kAXDescriptionAttribute))
        let help = clean(AXHelpers.str(el, kAXHelpAttribute))
        var id = clean(AXHelpers.str(el, kAXIdentifierAttribute))
        let val = formatValue(el, role: role)

        // Match chatgpt format: buttons whose Description equals ID (e.g. Multiply, Equals) print as "button Title".
        if role == "AXButton" {
            if title.isEmpty && !desc.isEmpty && desc == id {
                title = desc
                desc = ""
                id = ""
            } else if !title.isEmpty && desc.caseInsensitiveCompare(title) == .orderedSame {
                desc = ""
            }
        }

        var states: [String] = []
        if AXHelpers.bool(el, kAXEnabledAttribute) == false { states.append("disabled") }
        if AXHelpers.bool(el, kAXSelectedAttribute) == true { states.append("selected") }
        if AXHelpers.bool(el, "AXDisclosing") == true { states.append("expanded") }

        var attrs: [String] = []
        if !desc.isEmpty && desc != title { attrs.append("Description: \(desc)") }
        if !help.isEmpty { attrs.append("Help: \(help)") }
        if !id.isEmpty && id != title { attrs.append("ID: \(id)") }
        if !val.isEmpty && val != title { attrs.append("Value: \(val)") }

        let sec = secondaryActions(el)
        if !sec.isEmpty { attrs.append("Secondary Actions: \(sec.joined(separator: ", "))") }

        var head = roleDesc
        if !states.isEmpty { head += " (\(states.joined(separator: ", ")))" }
        if !title.isEmpty {
            head += " \(title)"
            if !attrs.isEmpty { head += ", " + attrs.joined(separator: ", ") }
        } else if !attrs.isEmpty {
            head += " " + attrs.joined(separator: ", ")
        }
        return head
    }

    private static func formatValue(_ el: AXUIElement, role: String) -> String {
        guard let raw = AXHelpers.attr(el, kAXValueAttribute) else { return "" }
        if let s = raw as? String {
            let trimmed = clean(s)
            if trimmed.count > 200 { return String(trimmed.prefix(200)) + "…" }
            return trimmed
        }
        if let n = raw as? NSNumber {
            if role == "AXCheckBox" || role == "AXRadioButton" || role == "AXSlider" || role == "AXSplitter" {
                return n.stringValue
            }
        }
        return ""
    }

    private static func secondaryActions(_ el: AXUIElement) -> [String] {
        var out: [String] = []
        for raw in AXHelpers.actions(el) {
            if primaryActions.contains(raw) { continue }
            if raw.hasPrefix("Name:") {
                let firstLine = raw.split(separator: "\n", maxSplits: 1).first ?? ""
                let name = String(firstLine.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                if !name.isEmpty && !out.contains(name) { out.append(name) }
                continue
            }
            if raw.hasPrefix("AX") {
                let name = formatAXActionName(String(raw.dropFirst(2)))
                if !name.isEmpty && !out.contains(name) { out.append(name) }
            }
        }
        return out
    }

    private static func formatAXActionName(_ s: String) -> String {
        switch s {
        case "ScrollUpByPage": return "Scroll Up"
        case "ScrollDownByPage": return "Scroll Down"
        case "ScrollLeftByPage": return "Scroll Left"
        case "ScrollRightByPage": return "Scroll Right"
        default:
            var words = ""
            for ch in s {
                if ch.isUppercase && !words.isEmpty { words.append(" ") }
                words.append(ch)
            }
            return words
        }
    }

    private static func humanizeRole(_ role: String) -> String {
        let stripped = role.hasPrefix("AX") ? String(role.dropFirst(2)) : role
        var out = ""
        for ch in stripped {
            if ch.isUppercase && !out.isEmpty { out.append(" ") }
            out.append(ch.lowercased())
        }
        return out.isEmpty ? "element" : out
    }

    private static func clean(_ s: String) -> String {
        s.replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespaces)
    }
}
