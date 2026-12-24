import SwiftUI

private struct MemoryRun: Decodable, Identifiable {
    let at: String?
    let instruction: String
    let actions: [String]?
    let answer: String?
    let state: String?
    var id: String { "\(at ?? "")|\(instruction)" }
}

private struct MemoryResponse: Decodable { let runs: [MemoryRun]? }

struct MemorySettings: View {
    @ObservedObject var supervisor: ServiceSupervisor
    @State private var runs: [MemoryRun] = []
    @State private var confirm = false
    @State private var error: String?

    var body: some View {
        SettingsPage(pane: .memory) {
            Section {
                if runs.isEmpty {
                    Text("Nothing remembered yet.").foregroundStyle(.secondary)
                } else {
                    ForEach(runs) { run in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(verbatim: Self.stamp(run.at)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                                Text(run.instruction).font(.system(size: 13, weight: .medium)).lineLimit(2)
                            }
                            if let actions = run.actions, !actions.isEmpty {
                                Text(verbatim: actions.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            Section {
                Button("Reset memory…", role: .destructive) { confirm = true }
                if let error { Text(verbatim: error).font(.caption).foregroundStyle(.red) }
            }
        }
        .task { await load() }
        .alert("Reset memory?", isPresented: $confirm) {
            Button("Reset", role: .destructive) { Task { await reset() } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func load() async {
        guard let (data, _) = try? await ControlBroker.session.data(from: supervisor.baseURL.appendingPathComponent("agent/memory")) else { return }
        runs = (try? JSONDecoder().decode(MemoryResponse.self, from: data))?.runs ?? []
    }

    private func reset() async {
        var req = URLRequest(url: supervisor.baseURL.appendingPathComponent("agent/memory/reset"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = Data("{}".utf8)
        let status = (try? await ControlBroker.session.data(for: req))?.1 as? HTTPURLResponse
        if status?.statusCode == 200 { runs = []; error = nil }
        else { error = String(ui: "Could not reset memory.") }
    }

    private static let isoFull: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let display: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    private static func stamp(_ raw: String?) -> String {
        guard let raw else { return "" }
        let date = isoFull.date(from: raw) ?? isoPlain.date(from: raw)
        return date.map { display.string(from: $0) } ?? raw
    }
}
