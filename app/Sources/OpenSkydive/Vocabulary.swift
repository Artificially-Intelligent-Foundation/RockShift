// Builds the per-session hotword list for Doubao streaming ASR: common desktop/agent terms,
// currently running apps, and any user-supplied words from Settings.
import AppKit
import Foundation

enum DoubaoHotwords {
    private static let builtIn = [
        "OpenSkydive",
        "Device Hub",
        "文件传输助手",
        "剪映",
        "微信",
        "WeChat",
        "iPhone",
        "iPad",
        "Claude",
        "Codex",
        "Antigravity",
        "Cursor",
        "Safari",
        "Finder",
        "Terminal",
        "Xcode",
        "Figma",
        "Slack",
        "Notion",
        "Calculator",
    ]

    /// Deduplicated hotwords (capped at 100) for Volcengine `request.corpus.context`.
    @MainActor
    static func collect(extra: String) -> [String] {
        var result: [String] = []
        var seen: Set<String> = []
        func add(_ raw: String) {
            let word = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !word.isEmpty, word.count <= 40 else { return }
            let key = word.lowercased()
            guard seen.insert(key).inserted else { return }
            result.append(word)
        }
        // User-supplied hotwords come first so they always fit within the cap.
        for part in extra.components(separatedBy: CharacterSet(charactersIn: ",，\n;；")) {
            add(part)
        }
        for word in builtIn { add(word) }
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            if let name = app.localizedName { add(name) }
        }
        return Array(result.prefix(100))
    }
}
