// Agent history is not collected.
import Foundation

struct AgentUsage: Identifiable {
    var id: String { client }
    var client: String
    var calls = 0
    var failures = 0
    var lastSeen = ""
    var lastCall = ""
    var unit = "calls"
}

enum ConnectedAgents {
    static func load() -> [AgentUsage] { [] }

    /// "2026-12-15T12:03:47.377Z" as a short local time.
    static func display(_ iso: String) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let d = f.date(from: iso) else { return iso }
        return d.formatted(date: .abbreviated, time: .shortened)
    }
}
