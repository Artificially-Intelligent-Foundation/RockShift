// The Agent capsule in the command bar's status row: a GlassDropdown whose card picks the decider mode,
// the attached MCP agent or the built-in planner model (POST /agent/decider).
import SwiftUI

struct AgentMenu: View {
    @ObservedObject var model: HUDModel
    @ObservedObject var supervisor: ServiceSupervisor
    let models: ModelStatus
    let decider: DeciderStatus
    @State private var open = false

    var body: some View {
        // The panel grows by HUDController.expandedExtra while `expanded` is set: the card needs that room.
        GlassDropdown(isOpen: $open, onRoomNeeded: { model.expanded = $0 }) {
            HStack(spacing: 7) {
                Image(systemName: models.agentSymbol).font(.system(size: 12, weight: .semibold))
                Text("Agent · " + HUDView.agentTitle(models.agentLabel)).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .rotationEffect(.degrees(open ? 180 : 0))
                    .animation(.spring(duration: 0.3), value: open)
            }
        } rows: { dismiss in
            VStack(alignment: .leading, spacing: 0) {
                header("Decider mode")
                item("Auto (MCP agent if attached)", decider.decider == "auto", dismiss) { ["decider": "auto"] }
                item("MCP agent only", decider.decider == "mcp", dismiss) { ["decider": "mcp"] }
                item("Built-in planner", decider.decider == "local", dismiss) { ["decider": "local"] }
                if !decider.bridges.isEmpty {
                    separator
                    header("Attached MCP agents")
                    ForEach(decider.bridges) { b in
                        item(b.label, decider.delegating && b.active, dismiss) { ["decider": "auto", "bridge_id": b.id] }
                    }
                }
                if !decider.providers.isEmpty {
                    separator
                    header("Built-in planner model")
                    ForEach(decider.providers) { p in
                        item("\(p.model) · \(p.kind) (\(p.name))", !decider.delegating && decider.provider == p.name, dismiss) {
                            ["decider": "local", "provider": p.name]
                        }
                    }
                }
            }
            .padding(6)
            .frame(minWidth: 250, alignment: .leading)
        }
        // A run (or anything else) that collapses the panel closes the card with it.
        .onChange(of: model.expanded) { _, e in if !e && open { open = false } }
        // `--agent-menu-open` opens the card once after launch, for scripted screenshots of the morph.
        .onAppear {
            guard CommandLine.arguments.contains("--agent-menu-open") else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { open = true }
        }
    }

    private func header(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.top, 6)
            .padding(.bottom, 3)
    }

    private var separator: some View {
        Rectangle().fill(Color.white.opacity(0.14)).frame(height: 1).padding(.horizontal, 10).padding(.vertical, 5)
    }

    private func item(_ title: String, _ checked: Bool, _ dismiss: @escaping () -> Void, body: @escaping () -> [String: Any]) -> some View {
        GlassMenuRow(title: title, checked: checked) {
            dismiss()
            Task { await supervisor.setDecider(body()) }
        }
    }
}

/// One row: a checkmark column, the title, and a soft highlight under the pointer.
struct GlassMenuRow: View {
    let title: String
    let checked: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).opacity(checked ? 1 : 0).frame(width: 13)
                Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(hover ? 0.16 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}
