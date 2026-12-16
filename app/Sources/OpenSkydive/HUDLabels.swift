// Display labels for the command bar's activity line: a friendly agent name from an MCP client id, and a
// short phrase for one executor step.
import AppKit

extension HUDModel {
    static func displayAgent(_ raw: String?) -> String {
        let s = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty || s == "unknown" { return "MCP Agent" }
        let base = s.split(separator: "/", maxSplits: 1).first.map(String.init)?.lowercased() ?? s.lowercased()
        switch base {
        case "claude-code", "claude-code-channel", "claude": return "Claude Code"
        case "codex", "codex-cli", "openai-codex": return "Codex"
        case "grok", "grok-cli": return "Grok"
        case "grok-bot": return "Grok Bot"
        case "workbuddy", "work-buddy": return "WorkBuddy"
        case "doubao", "doubao-work": return "Doubao"
        case "dsh", "dsh-mcp-client", "deepseek-harness": return "DeepSeek"
        case "opencode", "opencode-cli": return "OpenCode"
        case "omp", "omp-coding-agent", "oh-my-pi": return "Oh My Pi"
        case "openclaw", "openclaw-bundle-mcp", "openclaw-mcp": return "OpenClaw"
        case "hermes", "hermes-agent": return "Hermes"
        case "cindy", "cindy-desktop": return "Cindy"
        case "antigravity", "agy": return "Antigravity"
        default: return s
        }
    }

    /// "Click in TextEdit", or the step's own label when it says more than an element index.
    static func describe(action: String?, app: String?, label: String?) -> String {
        let verb = (action ?? "step").replacingOccurrences(of: "_", with: " ").capitalized
        let place = app.map { " in \(appName($0))" } ?? ""
        guard let label, !label.isEmpty, !label.hasPrefix("element ") else { return verb + place }
        return action == "type" ? "Typing \u{201C}\(label)\u{201D}\(place)" : "\(verb) \u{201C}\(label)\u{201D}\(place)"
    }

    private static var appNames: [String: String] = [:]

    /// "com.apple.calculator" -> "Calculator" (the installed app's display name); a plain name stays.
    static func appName(_ app: String) -> String {
        guard app.contains("."), !app.contains(" ") else { return app }
        if let known = appNames[app] { return known }
        let name = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app).map {
            FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "")
        } ?? app
        appNames[app] = name
        return name
    }
}
