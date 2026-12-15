// The Dock tile follows the command bar (founder 2026-12-16): at rest it shows the cursor, the ring with
// the white pointer; while the bar is open the pointer has flown out and the tile shows the check instead.
// Both images are read from the bundle and set explicitly, so a stale Dock icon cache never shows.
import AppKit

@MainActor
enum DockTile {
    private static func icon(_ name: String) -> NSImage? {
        Bundle.main.url(forResource: name, withExtension: "icns").flatMap(NSImage.init(contentsOf:))
    }
    private static let rest = icon("AppIcon")
    private static let open = icon("AppIconOpen")
    private static var isOpen: Bool?

    static func show(open: Bool) {
        guard isOpen != open, let image = open ? Self.open : rest else { return }
        isOpen = open
        NSApp.applicationIconImage = image
    }
}
