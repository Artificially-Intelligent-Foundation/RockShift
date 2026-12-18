// Settings > Skills: every skill the agent can use on this Mac (src/account/skill-index.js), shown a level at a
// time so a long list stays readable: first each skill's name and one-line description, grouped by where it comes
// from; expanded, the words that bring it in and its size; opened, its full text (SkillDetailSheet), which is
// read from the service only then. Signed out, the pane is locked (LockedFeaturePage).
import SwiftUI

struct SkillsSettings: View {
    @ObservedObject var account: AccountModel
    @State private var skills: [SkillInfo] = []
    @State private var folder: String?
    @State private var loading = false
    @State private var error: String?
    @State private var opened: SkillInfo?

    var body: some View {
        if account.status.signedIn { page } else { LockedFeaturePage(pane: .skills, model: account) }
    }

    private var page: some View {
        SettingsPage(pane: .skills) {
            overview
            ForEach(SkillSource.allCases) { source in
                let rows = skills.filter { $0.source == source.rawValue }
                if !rows.isEmpty {
                    Section {
                        ForEach(rows) { SkillRow(skill: $0) { opened = $0 } }
                    } header: {
                        Text(source.title)
                    } footer: {
                        Text(source.footer).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            if let error { Section { Text(error).foregroundStyle(.orange).font(.caption) } }
        }
        .task { await reload(sync: false) }
        .sheet(item: $opened) { SkillDetailSheet(client: account.client, skill: $0) }
    }

    private var overview: some View {
        Section {
            HStack(spacing: 16) {
                ForEach(SkillSource.allCases) { s in
                    VStack(spacing: 2) {
                        Text(verbatim: "\(skills.filter { $0.source == s.rawValue }.count)")
                            .font(.system(size: 20, weight: .semibold)).monospacedDigit()
                        Text(s.title).font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 4)
            HStack {
                Button(loading ? String(ui: "Syncing…") : String(ui: "Sync now")) { Task { await reload(sync: true) } }
                    .disabled(loading)
                if let folder {
                    Button("Open playbooks folder") {
                        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(URL(fileURLWithPath: folder))
                    }
                }
                Spacer()
                if let base = account.status.server, let url = URL(string: "\(base)/openskydive/console/skills") {
                    Button("Manage skills on the website…") { NSWorkspace.shared.open(url) }
                }
            }
        } footer: {
            Text("A skill comes into a task only when your words contain one of its triggers, so the agent reads just the guides that task needs. Your own playbooks win over account skills of the same name, and both win over the built-in ones.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func reload(sync: Bool) async {
        loading = true
        defer { loading = false }
        do {
            if sync { try await account.client.syncSkills() }
            let list = try await account.client.skillList()
            skills = list.skills
            folder = list.playbookDir
            error = nil
        } catch { self.error = error.localizedDescription }
    }
}

enum SkillSource: String, CaseIterable, Identifiable {
    case local, synced, builtin
    var id: String { rawValue }

    var title: String {
        switch self {
        case .local: return String(ui: "My playbooks")
        case .synced: return String(ui: "From my account")
        case .builtin: return String(ui: "Built-in")
        }
    }

    var footer: String {
        switch self {
        case .local: return String(ui: "Markdown files in the playbooks folder on this Mac. Edit them in any editor; the next task reads the change.")
        case .synced: return String(ui: "Skills from your account, kept in step on every Mac you sign in to. Edit them on the website.")
        case .builtin: return String(ui: "Guides that ship with OpenSkydive. They come in only when none of your own skills matches.")
        }
    }
}

/// One skill: its name and description; expanded, its triggers and size and a button to read it in full.
private struct SkillRow: View {
    let skill: SkillInfo
    let open: (SkillInfo) -> Void
    @State private var expanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 6) {
                LabeledContent("Triggers") {
                    Text(skill.triggers.isEmpty ? "—" : skill.triggers.joined(separator: " · "))
                        .multilineTextAlignment(.trailing).textSelection(.enabled)
                }
                LabeledContent("Length", value: String(ui: "\(skill.chars) characters"))
                if skill.overridden {
                    Label("Not used: a playbook of yours has the same name.", systemImage: "arrow.triangle.branch")
                        .font(.caption).foregroundStyle(.orange)
                }
                HStack { Spacer(); Button("Show full skill…") { open(skill) } }
            }
            .padding(.top, 4)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(skill.name).font(.system(size: 13, weight: .semibold))
                    if skill.overridden {
                        Text("Replaced").font(.caption2).padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Capsule().fill(.orange.opacity(0.18))).foregroundStyle(.orange)
                    }
                }
                if !skill.description.isEmpty {
                    Text(skill.description).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .opacity(skill.overridden ? 0.6 : 1)
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { expanded.toggle() } }
        }
    }
}

/// A skill's full text, read from the service when the sheet opens.
struct SkillDetailSheet: View {
    let client: AccountClient
    let skill: SkillInfo
    @Environment(\.dismiss) private var dismiss
    @State private var fullText: String?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(skill.name).font(.title2.bold())
            if !skill.description.isEmpty {
                Text(skill.description).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Text(String(ui: "Triggers: \(skill.triggers.joined(separator: " · "))"))
                .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            ScrollView {
                Group {
                    if let fullText {
                        Text(fullText).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                    } else if let error {
                        Text(error).foregroundStyle(.orange)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
            }
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.quaternary.opacity(0.5)))
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(24)
        .frame(width: 600, height: 520)
        .task {
            do { fullText = try await client.skill(skill.id).body ?? "" } catch { self.error = error.localizedDescription }
        }
    }
}
