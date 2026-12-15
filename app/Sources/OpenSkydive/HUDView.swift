// The command bar: a floating glass capsule with the input, a voice level meter, the mic, a "new
// task" control and a stop control, and under it a small capsule that says which model and
// service are in use, or what the run is doing. A caption over the input says whether the next
// message steers the running task, continues the last one, or starts a new one.
import SwiftUI

struct HUDView: View {
    @ObservedObject var model: HUDModel
    @ObservedObject var supervisor: ServiceSupervisor
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 8) {
            bar
            status
        }
        .padding(14)
        .onAppear { focused = true }
        .onChange(of: model.focusRequest) { focused = true }
    }

    private var bar: some View {
        HStack(spacing: 12) {
            input
            if model.isListening || model.phase == .running { LevelMeter(levels: model.levels, live: model.isListening) }
            controls
        }
        .padding(.leading, 22)
        .padding(.trailing, 8)
        .frame(width: 560, height: 56)
        .glass(in: Capsule())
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

    @ViewBuilder private var controls: some View {
        if model.mode != .fresh {
            Button(action: model.newTask) {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.white.opacity(0.10)))
            }
            .buttonStyle(.plain)
            .help("New task (⌘N)")
        }
        Button(action: model.toggleListening) {
            Image(systemName: "waveform")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(model.isListening ? Color.black.opacity(0.85) : Color.primary)
                .frame(width: 38, height: 38)
                .background(Circle().fill(model.isListening ? Color.white : Color.white.opacity(0.14)))
        }
        .buttonStyle(.plain)
        .help(model.isListening ? "Done speaking" : model.phase == .running ? "Speak a correction" : "Speak a task")
        if model.isBusy {
            Button(action: model.stop) {
                ZStack {
                    Circle().fill(.white)
                    RoundedRectangle(cornerRadius: 3).fill(Color.black.opacity(0.85)).frame(width: 12, height: 12)
                }
                .frame(width: 38, height: 38)
            }
            .buttonStyle(.plain)
            .help(model.isListening ? "Stop listening (Esc)" : "Stop (Esc)")
        }
    }

    /// While a run is going (or just ended) one capsule says what it does; otherwise two say which
    /// model serves the MCP tools (with its token quota) and which one plans for the command bar.
    @ViewBuilder private var status: some View {
        if let models = supervisor.health?.models, model.phase == .idle {
            HStack(spacing: 8) {
                capsule("point.3.connected.trianglepath.dotted", "MCP · " + models.mcpLabel).help(models.mcpHelp)
                capsule(models.agentSymbol, "Agent · " + models.agentLabel)
                    .help("The command bar's agent plans with \(models.agent?.model ?? "?") (\(models.agent?.provider ?? "?")).")
            }
            .frame(maxWidth: 560)
        } else {
            capsule(statusSymbol, statusText)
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

/// Five capsules that follow the microphone level; a slow shimmer while a run is going.
struct LevelMeter: View {
    var levels: [CGFloat]
    var live: Bool
    @State private var phase = 0.0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: live)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<levels.count, id: \.self) { i in
                    let h = live ? levels[i] : 0.3 + 0.25 * sin(t * 4 + Double(i) * 0.9)
                    Capsule().fill(Color.primary.opacity(0.75)).frame(width: 3, height: 4 + 18 * max(0.1, h))
                }
            }
            .frame(height: 24)
            .animation(.easeOut(duration: 0.12), value: levels)
        }
    }
}
