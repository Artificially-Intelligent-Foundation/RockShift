// The Agent capsule in the command bar's status row: a GlassDropdown whose card picks the decider mode,
// the attached MCP agent or the built-in planner model (POST /agent/decider). Under the planner model
// that was clicked (or is in use) a chip row sets its thinking level; under the attached agents, chip
// rows set the Claude Code decider's model and effort, which apply when that session next starts.
import SwiftUI

struct AgentMenu: View {
    @ObservedObject var model: HUDModel
    @ObservedObject var supervisor: ServiceSupervisor
    let models: ModelStatus
    let decider: DeciderStatus
    @State private var open = false
    /// The planner model whose thinking chips show; nil shows them under the model in use.
    @State private var shownProvider: String?

    var body: some View {
        // The panel grows by HUDController.menuExtra while `expanded` and `menuOpen` are set: the card needs that room.
        GlassDropdown(isOpen: $open, onRoomNeeded: { model.menuOpen = $0; model.expanded = $0 }) {
            HStack(spacing: Pill.spacing) {
                Image(systemName: models.agentSymbol)
                Text("Agent · \(HUDView.agentTitle(models.agentLabel))").lineLimit(1)
                PillChevron(open: open).animation(.spring(duration: 0.3), value: open)
            }
        } rows: { dismiss in
            VStack(alignment: .leading, spacing: 0) {
                header("Decider mode")
                item(Text("Auto (MCP agent if attached)"), decider.decider == "auto", dismiss) { ["decider": "auto"] }
                item(Text("MCP agent only"), decider.decider == "mcp", dismiss) { ["decider": "mcp"] }
                item(Text("Built-in planner"), decider.decider == "local", dismiss) { ["decider": "local"] }
                if !decider.bridges.isEmpty {
                    separator
                    header("Attached MCP agents")
                    ForEach(decider.bridges) { b in
                        item(Text(verbatim: b.label), decider.delegating && b.active, dismiss) { ["decider": "auto", "bridge_id": b.id] }
                    }
                }
                if let models = decider.claude_models, let efforts = decider.claude_efforts, !models.isEmpty {
                    separator
                    header("Claude Code · next start")
                    LevelChips(title: "Model", options: models, picked: decider.claude_model ?? "") { set(["claude_model": $0]) }
                    LevelChips(title: "Thinking", options: efforts, picked: decider.claude_effort ?? "") { set(["claude_effort": $0]) }
                }
                if !decider.providers.isEmpty {
                    separator
                    header("Built-in planner model")
                    ForEach(decider.providers) { p in
                        let inUse = !decider.delegating && decider.provider == p.name
                        GlassMenuRow(title: Text(verbatim: "\(p.model) · \(p.kind) (\(p.name))"), checked: inUse) {
                            // Picks the model and keeps the card open, so its thinking level can be set next.
                            shownProvider = p.name
                            set(["decider": "local", "provider": p.name])
                        }
                        if let levels = p.levels, !levels.isEmpty, shownProvider == p.name || (shownProvider == nil && inUse) {
                            LevelChips(title: "Thinking", options: levels, picked: p.level ?? "") {
                                set(["decider": "local", "provider": p.name, "reasoning": $0])
                            }
                        }
                    }
                }
            }
            .padding(6)
            .frame(minWidth: 250, alignment: .leading)
        }
        // A run (or anything else) that collapses the panel closes the card with it.
        .onChange(of: model.expanded) { _, e in if !e && open { open = false } }
        .onChange(of: open) { _, o in if !o { shownProvider = nil } }
        // `--agent-menu-open` opens the card once after launch, for scripted screenshots of the morph.
        .onAppear {
            guard CommandLine.arguments.contains("--agent-menu-open") else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { open = true }
        }
    }

    private func header(_ title: LocalizedStringKey) -> some View {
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

    /// Applies a change without closing the card.
    private func set(_ body: [String: Any]) {
        Task { await supervisor.setDecider(body) }
    }

    private func item(_ title: Text, _ checked: Bool, _ dismiss: @escaping () -> Void, body: @escaping () -> [String: Any]) -> some View {
        GlassMenuRow(title: title, checked: checked) {
            dismiss()
            Task { await supervisor.setDecider(body()) }
        }
    }
}

/// One row: a checkmark column, the title, and a soft highlight under the pointer.
struct GlassMenuRow: View {
    let title: Text
    let checked: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).opacity(checked ? 1 : 0).frame(width: 13)
                title.font(.system(size: 13, weight: .medium)).lineLimit(1)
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
