// Account-only panes (SettingsPane.needsAccount): signed out, Skills and Memory open on this page, which
// says what signing in unlocks and starts the sign-in, instead of the pane's own content. Also the row that
// links the Account page to those panes.
import SwiftUI

struct LockedFeaturePage: View {
    let pane: SettingsPane
    @ObservedObject var model: AccountModel

    var body: some View {
        SettingsPage(pane: pane) {
            Section {
                VStack(spacing: 10) {
                    Image(systemName: "lock.circle.fill")
                        .font(.system(size: 34)).foregroundStyle(.secondary)
                    Text("Sign in to unlock syncing skills and memory")
                        .font(.system(size: 15, weight: .semibold)).multilineTextAlignment(.center)
                    Text("Signed in, the agent follows your skills and remembers your context on every Mac you use, so tasks take fewer steps and go wrong less often.")
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button(model.waiting ? String(ui: "Waiting for the browser…") : String(ui: "Sign in with the website")) {
                            Task { await model.signIn() }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.waiting)
                        if model.waiting { Button("Cancel") { model.waiting = false } }
                    }
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            Section("What signing in unlocks") {
                perk("bolt.fill", "Skills", "Write a skill once on the website; every Mac you sign in to follows it when your words name the task.")
                perk("square.3.layers.3d", "Long-term memory", "Your requests and finished tasks are remembered, so the agent starts each task already knowing your context.")
                perk("eye", "See what the agent uses", "Browse every skill and memory note here, open any of them in full and delete what you no longer want.")
            }
            .disabled(true)
            if let e = model.error {
                Section { Text(e).foregroundStyle(.orange).font(.caption) }
            }
        }
    }

    private func perk(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).frame(width: 20).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .opacity(0.6)
    }
}

/// A row that opens another Settings pane: its icon, title and a short state on the right.
struct PaneLinkRow: View {
    let pane: SettingsPane
    let detail: String

    var body: some View {
        Button { SettingsView.request(pane) } label: {
            HStack(spacing: 8) {
                SettingsIcon(pane: pane, size: 20)
                Text(pane.title)
                Spacer()
                Text(detail).foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
