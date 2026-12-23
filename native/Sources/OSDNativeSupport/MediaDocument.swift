import Foundation
import UniformTypeIdentifiers

/// A window whose document is a movie or sound file. Asking such a window for its accessibility
/// children (even their count, or a title-bar button) lets a paused player start Live Text on the
/// frame; once the frame changes, the player takes no key at all (arrows, space, Escape), in the
/// background or in front, until the document is reopened (QuickTime Player, macOS 27, measured
/// 2026-12-18). Window-level attributes (AXTitle, AXDocument, AXSubrole), the menu bar and a
/// hit test at a point stay safe. So the helper never walks into such a window: the planner reads
/// its screenshot instead, and keys keep working.
public enum MediaDocument {
    /// True when `url` (a window's AXDocument) names an audiovisual file: movie, video or audio.
    public static func isAudiovisual(_ url: URL?) -> Bool {
        guard let url, !url.pathExtension.isEmpty,
              let type = UTType(filenameExtension: url.pathExtension.lowercased()) else { return false }
        return type.conforms(to: .audiovisualContent)
    }

    /// The window line the AX dump prints for a media window in place of its contents.
    public static func note(title: String) -> String {
        "standard window \(title), Description: media player; its contents are not listed (reading them " +
            "stops the player taking keys): read the screenshot, and use keys and the menu bar"
    }
}
