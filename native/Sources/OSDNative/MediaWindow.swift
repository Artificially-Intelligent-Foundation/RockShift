import ApplicationServices
import Foundation
import OSDNativeSupport

/// Media windows (see MediaDocument): decided from window-level attributes only, never children.
enum MediaWindow {
    static func isMedia(_ win: AXUIElement) -> Bool {
        guard AXHelpers.str(win, kAXRoleAttribute) == "AXWindow",
              let raw = AXHelpers.attr(win, kAXDocumentAttribute) as? String, !raw.isEmpty else { return false }
        return MediaDocument.isAudiovisual(URL(string: raw))
    }

    /// The app's main window when it shows a media document.
    static func mainIsMedia(pid: pid_t) -> Bool {
        guard let win = AXHelpers.mainWindowElement(pid: pid) else { return false }
        return isMedia(win)
    }
}
