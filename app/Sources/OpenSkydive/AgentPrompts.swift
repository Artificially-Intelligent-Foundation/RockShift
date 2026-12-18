// The words Settings > Connected Agents hands to an agent so it connects itself to OpenSkydive: one intro,
// numbered steps (edit a config file, run a command, restart) and a check. The same pieces build the
// "set it up by hand" steps. Every URL carries ?client=<id>, which the service logs as the client name
// (src/http.js resolveHttpClient), so the card can tell when that agent has called.
import Foundation

@MainActor
enum AgentPrompts {
    static func url(_ id: String) -> String {
        "http://127.0.0.1:\(AppSettings.shared.servicePort)/mcp?client=\(id)"
    }

    static func intro(_ name: String, _ url: String) -> String {
        String(ui: "Connect OpenSkydive to \(name) for me. OpenSkydive is a computer-use MCP server running on this Mac at \(url) (Streamable HTTP, no credentials).")
    }

    static func file(_ path: String, _ snippet: String) -> String {
        String(ui: "Add it to \(path). Create the file if it does not exist; if it does, back it up first, then merge this entry in and keep every other entry:") + "\n\n" + snippet
    }

    static func command(_ snippet: String) -> String { String(ui: "Run this command:") + "\n\n" + snippet }

    static func restart(_ name: String) -> String {
        String(ui: "Then tell me to restart \(name): it loads MCP servers when it starts.")
    }

    static var check: String {
        String(ui: "Once the openskydive tools are available, open Calculator, call observe on it and tell me what its display shows. Use only the openskydive tools for this, no shell commands.")
    }

    /// The intro, then the steps numbered.
    static func compose(_ intro: String, _ steps: [String]) -> String {
        ([intro] + steps.enumerated().map { "\($0.offset + 1). \($0.element)" }).joined(separator: "\n\n")
    }

    // MARK: Hand steps

    static func handFile(_ path: String) -> String { String(ui: "Add this to \(path), keeping any entries already there:") }
    static func handRestart(_ name: String) -> String { String(ui: "Restart \(name).") }

    // MARK: Snippets

    static func fenced(_ lang: String, _ body: String) -> String { "```\(lang)\n\(body)\n```" }

    static func dsh(_ url: String) -> String {
        """
        - insert:
            - id: mcp-openskydive
              name: '@deepseek-ai/dsh-mcp-client'
              config:
                serverName: openskydive
                transport: streamable-http
                url: \(url)
                toolCallTimeoutMs: 120000
        """
    }

    /// The mcpServers form WorkBuddy and Oh My Pi read; `timeout` in milliseconds when given.
    static func mcpServers(_ url: String, timeout: Int? = nil) -> String {
        let t = timeout.map { ",\n      \"timeout\": \($0)" } ?? ""
        return """
        {
          "mcpServers": {
            "openskydive": {
              "type": "http",
              "url": "\(url)"\(t)
            }
          }
        }
        """
    }

    static func opencode(_ url: String) -> String {
        """
        {
          "$schema": "https://opencode.ai/config.json",
          "mcp": {
            "servers": {
              "openskydive": {
                "type": "remote",
                "url": "\(url)",
                "oauth": false,
                "timeout": { "execution": 120000 }
              }
            }
          }
        }
        """
    }

    static func hermes(_ url: String) -> String {
        """
        mcp_servers:
          openskydive:
            url: "\(url)"
            timeout: 180
        """
    }
}
