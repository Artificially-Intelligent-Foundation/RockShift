// The Agent capsule in the command bar's status row: a GlassDropdown whose card picks, with checkmarks,
// the decider mode, the attached MCP agent, the Claude Code model (applied when that session next starts)
// and the built-in planner model (POST /agent/decider). Its last row, "Thinking · <level> ›", opens a
// second list in the same card: the thinking levels of whoever decides now (Claude Code, or the planner
// model in use), also picked with a checkmark.
import SwiftUI

struct AgentMenu: View {
    @ObservedObject var model: HUDModel
    @ObservedObject var supervisor: ServiceSupervisor
    let models: ModelStatus
    let decider: DeciderStatus
    @State private var open = false
    /// The card shows the thinking levels instead of the main list.
    @State private var levelsShown = false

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
                if levelsShown, let t = thinking { levels(t, dismiss) } else { main(dismiss) }
            }
            .padding(6)
            .frame(minWidth: 250, alignment: .leading)
        }
        // A run (or anything else) that collapses the panel closes the card with it.
        .onChange(of: model.expanded) { _, e in if !e && open { open = false } }
        .onChange(of: open) { _, o in if !o { levelsShown = false } }
        // `--agent-menu-open` opens the card once after launch (`--agent-menu-levels` on the level list),
        // for scripted screenshots.
        .onAppear {
            guard CommandLine.arguments.contains("--agent-menu-open") else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                levelsShown = CommandLine.arguments.contains("--agent-menu-levels")
                open = true
            }
        }
    }

    @ViewBuilder private func main(_ dismiss: @escaping () -> Void) -> some View {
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
        if claudeAttached, let names = decider.claude_models, !names.isEmpty {
            separator
            header("Claude Code model · next start")
            ForEach(names, id: \.self) { m in
                item(Text(verbatim: MenuNames.label(m)), decider.claude_model == m, dismiss) { ["claude_model": m] }
            }
        }
        if !decider.providers.isEmpty {
            separator
            header("Built-in planner model")
            ForEach(decider.providers) { p in
                item(Text(verbatim: "\(p.model) · \(p.kind) (\(p.name))"), !decider.delegating && decider.provider == p.name, dismiss) {
                    ["decider": "local", "provider": p.name]
                }
            }
        }
        if let t = thinking {
            separator
            GlassMenuRow(title: Text("Thinking"), checked: false, detail: Text(verbatim: MenuNames.label(t.picked)), chevron: true) {
                levelsShown = true
            }
        }
    }

    @ViewBuilder private func levels(_ t: Thinking, _ dismiss: @escaping () -> Void) -> some View {
        Button { levelsShown = false } label: {
            HStack(spacing: 7) {
                Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold)).frame(width: 13)
                Text("Thinking").font(.system(size: 13, weight: .semibold))
                Text(verbatim: "· \(t.target)").font(.system(size: 12.5)).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        separator
        ForEach(t.options, id: \.self) { o in
            item(Text(verbatim: MenuNames.label(o)), o == t.picked, dismiss) { t.body(o) }
        }
    }

    /// Whose thinking level the menu sets: Claude Code while it decides, else the planner model in use.
    private struct Thinking {
        let target: String
        let options: [String]
        let picked: String
        let body: (String) -> [String: Any]
    }

    private var claudeAttached: Bool { decider.bridges.contains { $0.client.lowercased().contains("claude") } }

    private var thinking: Thinking? {
        if decider.delegating, claudeAttached, let efforts = decider.claude_efforts, !efforts.isEmpty {
            return Thinking(target: String(localized: "Claude Code · next start"), options: efforts,
                            picked: decider.claude_effort ?? "") { ["claude_effort": $0] }
        }
        guard !decider.delegating, let p = decider.providers.first(where: { $0.name == decider.provider }),
              let levels = p.levels, !levels.isEmpty else { return nil }
        return Thinking(target: p.model, options: levels, picked: p.level ?? "") { ["provider": p.name, "reasoning": $0] }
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

    private func item(_ title: Text, _ checked: Bool, _ dismiss: @escaping () -> Void, body: @escaping () -> [String: Any]) -> some View {
        GlassMenuRow(title: title, checked: checked) {
            dismiss()
            Task { await supervisor.setDecider(body()) }
        }
    }
}
