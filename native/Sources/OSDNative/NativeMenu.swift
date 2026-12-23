import ApplicationServices
import Foundation

enum NativeMenu {
    private static func children(_ element: AXUIElement) -> [AXUIElement] {
        AXHelpers.children(element).flatMap { child -> [AXUIElement] in
            AXHelpers.str(child, kAXRoleAttribute) == "AXMenu" ? AXHelpers.children(child) : [child]
        }
    }
    private static func resolve(pid: pid_t, path: [String]) throws -> AXUIElement {
        guard AXIsProcessTrusted() else { throw NativeError.permission("accessibility") }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        guard let raw = AXHelpers.attr(app, kAXMenuBarAttribute) else { throw NativeError.notFound("app has no accessible menu bar") }
        var current = raw as! AXUIElement
        for title in path {
            let matches = children(current).filter { AXHelpers.str($0, kAXTitleAttribute).caseInsensitiveCompare(title) == .orderedSame }
            guard matches.count == 1, let match = matches.first else { throw NativeError.notFound("menu title is missing or ambiguous: \(title)") }
            current = match
        }
        return current
    }
    static func list(pid: pid_t, path: [String]) throws -> [String: Any] {
        let parent = try resolve(pid: pid, path: path)
        let items: [[String: Any]] = children(parent).compactMap { element in
            let title = AXHelpers.str(element, kAXTitleAttribute)
            guard !title.isEmpty else { return nil }
            return ["title": title, "enabled": AXHelpers.bool(element, kAXEnabledAttribute) != false, "submenu": !children(element).isEmpty]
        }
        return ["items": items]
    }
    static func select(pid: pid_t, path: [String]) throws -> [String: Any] {
        let target = try resolve(pid: pid, path: path)
        guard AXHelpers.str(target, kAXRoleAttribute) == "AXMenuItem" else { throw NativeError.invalidArgs("path must name a menu item") }
        guard AXHelpers.bool(target, kAXEnabledAttribute) != false else { throw NativeError.failed("menu item is disabled") }
        defer { _ = MenuGuard.closeOpen(pid: pid) }
        guard AXUIElementPerformAction(target, kAXPressAction as CFString) == .success else { throw NativeError.failed("menu item could not be selected") }
        return ["chosen": AXHelpers.str(target, kAXTitleAttribute)]
    }
}
