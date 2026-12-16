// The command bar: a floating glass capsule with the input, a voice level meter while listening,
// the mic or a stop control, and under it a small capsule that says which model and service are in use, or
// what the run is doing. A caption over the input says whether the next message steers the
// running task, continues the last one, or starts a new one (⌘N, handled by HUDController).
import SwiftUI

struct HUDView: View {
    @ObservedObject var model: HUDModel
    @ObservedObject var supervisor: ServiceSupervisor
    /// Opens the Settings window (the gear capsule in the status row).
    var openSettings: () -> Void = {}
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 8) {
            bar
            status
        }
        // Liquid Glass is drawn by the compositor, so the panel's own pixels under a glass capsule are
        // fully transparent, and macOS passes clicks on such pixels to the window below: without this
        // invisible fill the gear and Agent capsules (and the gaps around them) never get a click.
        .background(Color.black.opacity(0.01))
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { focused = true }
        .onChange(of: model.focusRequest) { focused = true }
    }

    private var bar: some View {
        HStack(spacing: 12) {
            input
            if model.isListening { LevelMeter(levels: model.levels) }
            controls
        }
        .padding(.leading, 22)
        .padding(.trailing, 8)
        .frame(width: 560, height: 56)
        // Dark grey liquid glass; light text on it whatever the system appearance.
        .glass(in: Capsule(), tint: Color(white: 0.16, opacity: 0.78))
        .environment(\.colorScheme, .dark)
        .overlay { if model.isListening { VoiceGlow(shape: Capsule(), levels: model.levels) } }
    }

    @ViewBuilder private var input: some View {
        if model.isListening {
            VStack(alignment: .leading, spacing: 1) {
                Text("I'm all ears…").font(.system(size: 17, weight: .semibold))
                let heard = model.text.isEmpty ? model.listeningLanguage : model.text
                if !heard.isEmpty { Text(heard).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                if let caption { Text(caption).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary) }
                TextField(placeholder, text: $model.text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 17, weight: .medium))
                    .focused($focused)
                    .onSubmit { model.submit() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var caption: String? {
        switch model.mode {
        case .steer: return "Steering the running task"
        case .continueLast: return "Continuing the last task · ⌘N for a new one"
        case .fresh: return model.startFresh ? (model.phase == .running ? "New task · replaces the running one" : "New task") : nil
        }
    }

    private var placeholder: String {
        switch model.mode {
        case .steer: return "Add a correction, or press Esc to stop"
        case .continueLast: return "Follow up on the last task"
        case .fresh: return "Describe a task for your Mac"
        }
    }

    /// One control at a time. While listening, a stop button ends voice mode and sends the take in
    /// progress (Esc discards it); while a run is going, a stop button ends the run (Fn still speaks a
    /// correction); otherwise the mic.
    @ViewBuilder private var controls: some View {
        if model.isListening {
            stopButton(action: model.toggleListening).help("Stop voice mode (Esc discards what you are saying)")
        } else if model.isBusy {
            stopButton(action: model.stop).help("Stop (Esc)")
        } else {
            Button(action: model.toggleListening) {
                Image(systemName: "waveform")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.primary)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.white.opacity(0.14)))
            }
            .buttonStyle(.plain)
            .help("Voice mode: keeps listening and runs what is meant for OpenSkydive until you stop it")
        }
    }

    private func stopButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle().fill(.white)
                RoundedRectangle(cornerRadius: 3).fill(Color.black.opacity(0.85)).frame(width: 12, height: 12)
            }
            .frame(width: 38, height: 38)
        }
        .buttonStyle(.plain)
    }

    /// While a run is going (or just ended) one capsule says what it does; otherwise two say which
    /// model serves the MCP tools (with its token quota) and which one plans for the command bar.
    /// Idle: the gear capsule joins the row and opens Settings. With any run (or its result) the gear
    /// is gone and the output card takes the full bar width.
    @ViewBuilder private var status: some View {
        if model.phase == .idle {
            HStack(spacing: 8) {
                if let models = supervisor.health?.models {
                    // The MCP capsule keeps its full text; the longer Agent name is the one that truncates.
                    capsule("point.3.connected.trianglepath.dotted", "MCP · " + models.mcpLabel).help(models.mcpHelp).layoutPriority(1)
                    agentCapsule(models)
                } else {
                    capsule(statusSymbol, statusText)
                }
                settingsCapsule
            }
            .frame(maxWidth: 560)
        } else {
            outputCard
        }
    }

    /// The run output as wide as the bar: two lines while closed, the whole transcript once opened
    /// (the panel grows downward); a click on the card toggles it.
    private var outputCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: statusSymbol).font(.system(size: 12, weight: .semibold)).padding(.top, 2)
                if model.expanded {
                    Text("Output").font(.system(size: 13, weight: .semibold))
                } else {
                    Text(model.activity).font(.system(size: 13, weight: .semibold)).lineLimit(2).truncationMode(.tail)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    .rotationEffect(.degrees(model.expanded ? 180 : 0)).padding(.top, 3)
            }
            if model.expanded {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(model.transcript.enumerated()), id: \.offset) { i, line in
                                Text(line).font(.system(size: 12)).textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading).id(i)
                            }
                        }
                    }
                    .frame(maxHeight: HUDController.expandedExtra - 70)
                    .onChange(of: model.transcript.count) { proxy.scrollTo(model.transcript.count - 1, anchor: .bottom) }
                    .onChange(of: model.transcript.last) { proxy.scrollTo(model.transcript.count - 1, anchor: .bottom) }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: 560, alignment: .leading)
        .glass(in: RoundedRectangle(cornerRadius: 20, style: .continuous), tint: Color(white: 0.16, opacity: 0.78))
        .environment(\.colorScheme, .dark)
        .overlay { if model.phase == .running { RunSweep(shape: RoundedRectangle(cornerRadius: 20, style: .continuous)) } }
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.easeOut(duration: 0.18)) { model.expanded.toggle() } }
        .help(model.expanded ? "Collapse the output" : "Expand the output")
    }

    private var settingsCapsule: some View {
        Button(action: openSettings) {
            Image(systemName: "gearshape")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 30, height: 30)
                .contentShape(Capsule())
                .glass(in: Capsule())
        }
        .buttonStyle(.plain)
        .help("Settings")
    }

    @ViewBuilder private func agentCapsule(_ models: ModelStatus) -> some View {
        if let d = supervisor.health?.decider {
            Menu {
                Section("Decider mode") {
                    deciderItem("Auto (MCP agent if attached)", checked: d.decider == "auto") { ["decider": "auto"] }
                    deciderItem("MCP agent only", checked: d.decider == "mcp") { ["decider": "mcp"] }
                    deciderItem("Built-in planner", checked: d.decider == "local") { ["decider": "local"] }
                }
                if !d.bridges.isEmpty {
                    Section("Attached MCP agents") {
                        ForEach(d.bridges) { b in
                            deciderItem(b.label, checked: d.delegating && b.active) { ["decider": "auto", "bridge_id": b.id] }
                        }
                    }
                }
                if !d.providers.isEmpty {
                    Section("Built-in planner model") {
                        ForEach(d.providers) { p in
                            deciderItem("\(p.model) · \(p.kind) (\(p.name))", checked: !d.delegating && d.provider == p.name) {
                                ["decider": "local", "provider": p.name]
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: models.agentSymbol).font(.system(size: 12, weight: .semibold))
                    // The borderless menu sizes to its title, so a long name is shortened here.
                    Text("Agent · " + Self.agentTitle(models.agentLabel)).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.visible)
            .fixedSize()
            // The borderless menu style drops a label's background, so the capsule wraps the menu itself.
            .padding(.horizontal, 12)
            .frame(height: 30)
            .glass(in: Capsule())
            .help("Click to switch the command bar's decision model. Current: \(models.agent?.model ?? "?") (\(models.agent?.provider ?? "?")).")
        } else {
            capsule(models.agentSymbol, "Agent · " + models.agentLabel)
                .help("The command bar's agent plans with \(models.agent?.model ?? "?") (\(models.agent?.provider ?? "?")).")
        }
    }

    /// "claude-code/2.1.348 (opus) · mcp" -> "claude-code (opus) · mcp": the client version only crowds the row.
    static func agentTitle(_ label: String) -> String {
        middleTruncated(label.replacingOccurrences(of: "/[0-9][0-9.]*", with: "", options: .regularExpression), 26)
    }

    static func middleTruncated(_ s: String, _ limit: Int) -> String {
        guard s.count > limit, limit > 2 else { return s }
        let head = (limit - 1) / 2
        return String(s.prefix(head)) + "…" + String(s.suffix(limit - 1 - head))
    }

    private func deciderItem(_ title: String, checked: Bool, body: @escaping () -> [String: Any]) -> some View {
        Button {
            Task { await supervisor.setDecider(body()) }
        } label: {
            if checked { Label(title, systemImage: "checkmark") } else { Text(title) }
        }
    }

    private func capsule(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
            Text(text).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
        .glass(in: Capsule())
    }

    private var statusSymbol: String {
        switch model.phase {
        case .running: return "sparkle"
        case .queued: return "tray.and.arrow.down"
        case .failed: return "exclamationmark.triangle"
        case .finished: return "checkmark.circle"
        default:
            if case .down = supervisor.mode { return "bolt.slash" }
            return "cpu"
        }
    }

    private var statusText: String {
        switch model.phase {
        case .running, .queued, .failed, .finished:
            let a = model.activity
            return a.count > 72 ? String(a.prefix(71)) + "…" : a
        default:
            guard let h = supervisor.health else { return supervisor.summary.replacingOccurrences(of: "Service: ", with: "") }
            return "\(h.model ?? "model") · \(h.provider ?? "provider") · ready"
        }
    }
}

/// Five capsules that follow the microphone level while listening.
struct LevelMeter: View {
    var levels: [CGFloat]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<levels.count, id: \.self) { i in
                Capsule().fill(Color.primary.opacity(0.75)).frame(width: 3, height: 4 + 18 * max(0.1, levels[i]))
            }
        }
        .frame(height: 24)
        .animation(.easeOut(duration: 0.12), value: levels)
    }
}
