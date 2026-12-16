// The user's vocabulary for voice input, shared by every engine. Terms tell the recognizer what to
// expect (Apple: AnalysisContext contextual strings; Doubao: request.corpus hotwords) and tell the
// rewrite how to spell them. An entry "heard => meant" is also a fixed correction, applied to every
// take as it is heard, before the rewrite. Built-in terms and running app names are added per take.
import AppKit
import Foundation

enum Vocabulary {
    struct Correction: Equatable { let heard: String; let meant: String }

    private static let builtIn = [
        "OpenSkydive", "Device Hub", "文件传输助手", "剪映", "微信", "WeChat", "iPhone", "iPad",
        "Claude", "Claude Code", "Codex", "Antigravity", "Cursor", "Safari", "Finder", "Terminal",
        "Xcode", "Figma", "Slack", "Notion", "Calculator",
    ]
    private static let separators = CharacterSet(charactersIn: ",，\n;；")
    private static let arrows = ["=>", "→", "->"]

    /// Terms and corrections from the Settings field: entries split by commas, semicolons or lines.
    static func parse(_ text: String) -> (terms: [String], corrections: [Correction]) {
        var terms: [String] = [], corrections: [Correction] = []
        for raw in text.components(separatedBy: separators) {
            let entry = raw.trimmingCharacters(in: .whitespaces)
            guard !entry.isEmpty else { continue }
            if let arrow = arrows.first(where: { entry.contains($0) }) {
                let parts = entry.components(separatedBy: arrow).map { $0.trimmingCharacters(in: .whitespaces) }
                guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { continue }
                corrections.append(Correction(heard: parts[0], meant: parts[1]))
                terms.append(parts[1])
            } else {
                terms.append(entry)
            }
        }
        return (terms, corrections)
    }

    /// Deduplicated terms (at most 100): the user's first, then built-in ones, then running apps.
    @MainActor
    static func collect(extra: String) -> [String] {
        var result: [String] = []
        var seen: Set<String> = []
        func add(_ raw: String) {
            let word = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !word.isEmpty, word.count <= 40, seen.insert(word.lowercased()).inserted else { return }
            result.append(word)
        }
        parse(extra).terms.forEach(add)
        builtIn.forEach(add)
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            if let name = app.localizedName { add(name) }
        }
        return Array(result.prefix(100))
    }

    /// Applies the user's fixed corrections, ignoring case.
    static func correct(_ text: String, extra: String) -> String {
        parse(extra).corrections.reduce(text) {
            $0.replacingOccurrences(of: $1.heard, with: $1.meant, options: .caseInsensitive)
        }
    }
}
