import Foundation

/// Pure parsing helpers for Command menu shortcuts (`cmd+s`, `cmd+shift+t`) and shifted character
/// payloads on AppKit `NSEvent` key equivalents.
public enum ShortcutSpec {
    /// Parse a Command shortcut into `(uppercaseKey, AXMenuItemCmdModifiers)` where bit 0 = Shift,
    /// bit 1 = Option, bit 2 = Control. Returns nil when not a single-character Command chord.
    public static func parseCmd(_ spec: String) -> (key: String, axModifiers: Int)? {
        let parts = spec.split(separator: "+")
            .map { String($0).trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty }
        guard parts.count >= 2, let key = parts.last, key.count == 1 else { return nil }
        let mods = Set(parts.dropLast())
        guard mods.contains("cmd") || mods.contains("command") || mods.contains("super") || mods.contains("meta") else {
            return nil
        }
        var axMod = 0
        if mods.contains("shift") { axMod |= 1 }
        if mods.contains("alt") || mods.contains("opt") || mods.contains("option") { axMod |= 2 }
        if mods.contains("ctrl") || mods.contains("control") { axMod |= 4 }
        return (key.uppercased(), axMod)
    }

    /// AppKit `characters` and `charactersIgnoringModifiers` for a single-character key token.
    /// In AppKit, `charactersIgnoringModifiers` ignores Cmd/Opt/Ctrl but preserves Shift.
    public static func letterCharacters(for token: String, shift: Bool) -> (String, String)? {
        guard token.count == 1, let ch = token.first else { return nil }
        let shifted = shift ? ch.uppercased() : ch.lowercased()
        return (shifted, shifted)
    }
}
