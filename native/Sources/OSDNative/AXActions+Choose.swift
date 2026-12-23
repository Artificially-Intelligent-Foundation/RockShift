import ApplicationServices
import Foundation
import OSDNativeSupport

// A pop-up or menu button in a background app. AXPress opens its menu, which then stays open until
// the request's reset closes it (MenuGuard), and the AX dump lists no menu items, so an agent could
// open such a menu but never pick from it (a chart's type pop-up in a format sidebar, a toolbar's
// overflow pop-up). Here the menu is opened, read and left within one click: with an option, the
// item it names (MenuPick) is pressed; without one, the items' titles come back and the menu is
// cancelled, so the next click can name one. Measured on a slide's chart-type pop-up (2026-12-18):
// open, read 28 items and press one in 87 ms, with the app in the background.
extension AXActions {
    static func opensMenu(_ el: AXUIElement) -> Bool {
        let role = AXHelpers.str(el, kAXRoleAttribute)
        return role == "AXPopUpButton" || role == "AXMenuButton"
    }

    /// nil when the element at `index` is no pop-up or menu button (or refused both actions): the
    /// caller goes on with a plain click. A press that opened no menu (a button that acts on press)
    /// answers [:], since it was the click.
    static func choose(pid: pid_t, index: Int, option: String?, store: AXStore) throws -> [String: Any]? {
        guard AXIsProcessTrusted() else { throw NativeError.permission("accessibility") }
        guard let el = store.element(pid: pid, index: index), opensMenu(el) else {
            if option != nil { throw NativeError.invalidArgs("option is for a pop-up or menu button; element \(index) is neither") }
            return nil
        }
        let available = Set(AXHelpers.actions(el))
        let action = available.contains("AXPress") ? "AXPress" : "AXShowMenu"
        guard AXUIElementPerformAction(el, action as CFString) == .success else { return nil }
        MenuGuard.opened(el, pid: pid)
        // A pop-up button always opens a menu, a busy app only later: wait longer for one, and never
        // leave a late menu open (its loop would defer the app's Apple events).
        let popUp = AXHelpers.str(el, kAXRoleAttribute) == "AXPopUpButton"
        guard let menu = openMenu(of: el, tries: popUp ? 80 : 20) else {
            if popUp {
                _ = MenuGuard.closeOpen(pid: pid)
                throw NativeError.failed("the pop-up's menu did not open within 2 s (the app may be busy); nothing was chosen, try again")
            }
            if let option { throw NativeError.notFound("element \(index) was pressed but opened no menu to choose \"\(option)\" from") }
            return [:]
        }
        let items = AXHelpers.children(menu).filter {
            AXHelpers.str($0, kAXRoleAttribute) == "AXMenuItem" && AXHelpers.bool($0, kAXEnabledAttribute) != false
        }
        let titles = items.map { AXHelpers.str($0, kAXTitleAttribute) }
        let shown = titles.filter { !$0.isEmpty }
        guard let option else {
            _ = AXUIElementPerformAction(menu, kAXCancelAction as CFString)
            return ["menu": shown]
        }
        guard let i = MenuPick.index(of: option, in: titles) else {
            _ = AXUIElementPerformAction(menu, kAXCancelAction as CFString)
            throw NativeError.notFound("no single menu item matches \"\(option)\"; the menu holds: \(shown.joined(separator: " | "))")
        }
        guard AXUIElementPerformAction(items[i], kAXPressAction as CFString) == .success else {
            _ = AXUIElementPerformAction(menu, kAXCancelAction as CFString)
            throw NativeError.failed("the menu item \"\(titles[i])\" did not accept a press")
        }
        // A pressed item normally ends the menu; one still open keeps the app's menu loop running,
        // which defers every Apple event (seen: a document no longer opened). Close it, and report a
        // pop-up that does not show the item as not chosen.
        let closed = waitGone(menu: menu, of: el)
        if !closed { _ = AXUIElementPerformAction(menu, kAXCancelAction as CFString) }
        let shows = AXHelpers.str(el, kAXValueAttribute)
        if AXHelpers.str(el, kAXRoleAttribute) == "AXPopUpButton", !shows.isEmpty, MenuPick.index(of: titles[i], in: [shows]) == nil {
            throw NativeError.failed("pressed the menu item \"\(titles[i])\", but the pop-up still shows \"\(shows)\"\(closed ? "" : " and its menu stayed open (cancelled)"): nothing was chosen")
        }
        return ["chosen": titles[i]]
    }

    /// Whether the menu `el` opened has closed, waited for up to 1 s.
    private static func waitGone(menu: AXUIElement, of el: AXUIElement) -> Bool {
        for _ in 0..<40 {
            if !AXHelpers.children(el).contains(where: { AXHelpers.str($0, kAXRoleAttribute) == "AXMenu" }) { return true }
            usleep(25_000)
        }
        return false
    }

    /// The menu `el` opened (its child), waited for `tries` x 25 ms.
    private static func openMenu(of el: AXUIElement, tries: Int) -> AXUIElement? {
        for _ in 0..<tries {
            if let m = AXHelpers.children(el).first(where: { AXHelpers.str($0, kAXRoleAttribute) == "AXMenu" }) { return m }
            usleep(25_000)
        }
        return nil
    }
}
