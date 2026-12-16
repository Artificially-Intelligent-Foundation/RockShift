// The main menu shown while OpenSkydive is the active Dock app: app, Edit (so ⌘C/⌘V/⌘A work in the
// command bar and settings fields) and Window.
import AppKit

@MainActor
enum MainMenu {
    static func install(target: AppDelegate) {
        let main = NSMenu()

        let app = NSMenu(title: "OpenSkydive")
        app.addItem(withTitle: String(localized: "About OpenSkydive"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        let settings = app.addItem(withTitle: String(localized: "Settings…"), action: #selector(AppDelegate.openSettings), keyEquivalent: ",")
        settings.target = target
        let bar = app.addItem(withTitle: String(localized: "Open Command Bar"), action: #selector(AppDelegate.toggleHUD), keyEquivalent: "")
        bar.target = target
        let perms = app.addItem(withTitle: String(localized: "Permissions…"), action: #selector(AppDelegate.openOnboarding), keyEquivalent: "")
        perms.target = target
        let support = app.addItem(withTitle: String(localized: "Contact Support…"), action: #selector(AppDelegate.contactSupport), keyEquivalent: "")
        support.target = target
        if WhatsNewFeed.shared != nil {
            let news = app.addItem(withTitle: String(localized: "What's New"), action: #selector(AppDelegate.openWhatsNew), keyEquivalent: "")
            news.target = target
        }
        app.addItem(.separator())
        app.addItem(withTitle: String(localized: "Hide OpenSkydive"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let others = app.addItem(withTitle: String(localized: "Hide Others"), action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        others.keyEquivalentModifierMask = [.command, .option]
        app.addItem(withTitle: String(localized: "Show All"), action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: String(localized: "Quit OpenSkydive"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        add(app, to: main)

        let edit = NSMenu(title: String(localized: "Edit"))
        edit.addItem(withTitle: String(localized: "Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: String(localized: "Redo"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: String(localized: "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: String(localized: "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: String(localized: "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: String(localized: "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        add(edit, to: main)

        let window = NSMenu(title: String(localized: "Window"))
        window.addItem(withTitle: String(localized: "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: String(localized: "Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        add(window, to: main)
        NSApp.windowsMenu = window

        NSApp.mainMenu = main
    }

    private static func add(_ menu: NSMenu, to main: NSMenu) {
        let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
        item.submenu = menu
        main.addItem(item)
    }
}
