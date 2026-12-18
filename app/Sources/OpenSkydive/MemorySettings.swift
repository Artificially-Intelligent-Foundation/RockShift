// Settings > Memory: the long-term memory kept in the account (docs/account.md#long-term-memory). The switch,
// then the notes newest first, a few at a time: each says whether it is something the user asked for (🔴) or a
// task the agent finished (✅), and any can be deleted. Signed out, the pane is locked (LockedFeaturePage).
import SwiftUI

struct MemorySettings: View {
    @ObservedObject var account: AccountModel
    @State private var query = ""
    @State private var shown = MemorySettings.page
    @State private var loading = false
    private static let page = 12

    var body: some View {
        if account.status.signedIn { content } else { LockedFeaturePage(pane: .memory, model: account) }
    }

    private var content: some View {
        SettingsPage(pane: .memory) {
            Section {
                Toggle("Keep a long-term memory in my account", isOn: Binding(
                    get: { account.status.memorySync },
                    set: { on in Task {
                        await account.run { try await account.client.memorySync(on) }
                        account.notes = on ? ((try? await account.client.memory()) ?? []) : []
                    } }))
            } footer: {
                Text("When on, what you ask for and the tasks the agent finishes are kept in your account and given to the agent at the start of each task, on any Mac you sign in to. Your current words always win over what it remembers.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if account.status.memorySync { notesSection }
            if let e = account.error { Section { Text(e).foregroundStyle(.orange).font(.caption) } }
        }
        .task { await reload() }
    }

    private var notesSection: some View {
        let all = account.notes.reversed().filter { query.isEmpty || $0.text.localizedCaseInsensitiveContains(query) }
        return Section {
            if account.notes.count > MemorySettings.page {
                TextField("Search memory", text: $query).textFieldStyle(.roundedBorder)
            }
            if all.isEmpty {
                Text(loading ? String(ui: "Loading…") : String(ui: "Nothing remembered yet. Notes appear here after your next tasks."))
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(all.prefix(shown))) { MemoryRow(note: $0, delete: delete) }
            if all.count > shown {
                Button(String(ui: "Show \(min(MemorySettings.page, all.count - shown)) more of \(all.count - shown)")) {
                    shown += MemorySettings.page
                }
                .buttonStyle(.borderless)
            }
        } header: {
            HStack {
                Text("Remembered (\(account.notes.count))")
                Spacer()
                Button { Task { await reload() } } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless).help("Reload the memory").accessibilityLabel("Reload")
            }
        } footer: {
            Text("The agent is given the newest 40 notes. Delete a line and no Mac uses it again.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func reload() async {
        guard account.status.memorySync else { return }
        loading = true
        defer { loading = false }
        if let n = try? await account.client.memory() { account.notes = n }
    }

    private func delete(_ note: MemoryNote) {
        Task {
            do {
                try await account.client.deleteMemory(note.id)
                account.notes.removeAll { $0.id == note.id }
            } catch { account.error = error.localizedDescription }
        }
    }
}

/// One note: its kind, its text without the marker, when it was kept, and delete.
private struct MemoryRow: View {
    let note: MemoryNote
    let delete: (MemoryNote) -> Void

    var body: some View {
        let asked = note.text.hasPrefix("🔴")
        let done = note.text.hasPrefix("✅")
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: asked ? "person.wave.2" : done ? "checkmark.circle" : "text.bubble")
                .foregroundStyle(asked ? Color.accentColor : done ? .green : .secondary)
                .frame(width: 18)
                .help(asked ? String(ui: "Something you asked for") : done ? String(ui: "A task the agent finished") : "")
            VStack(alignment: .leading, spacing: 2) {
                Text(text(asked || done)).font(.callout).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                if let d = note.createdAt?.prefix(10) { Text(String(d)).font(.caption2).foregroundStyle(.tertiary) }
            }
            Spacer()
            Button { delete(note) } label: { Image(systemName: "trash") }
                .buttonStyle(.borderless).accessibilityLabel("Delete")
        }
    }

    private func text(_ marked: Bool) -> String {
        marked ? String(note.text.dropFirst()).trimmingCharacters(in: .whitespaces) : note.text
    }
}
