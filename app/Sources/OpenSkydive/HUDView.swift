// The command bar: a floating glass capsule with the input, a voice level meter, the mic and a
// stop control, and under it a small capsule that says which model and service are in use.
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
            if model.phase == .listening || model.phase == .running { LevelMeter(levels: model.levels, live: model.phase == .listening) }
            controls
        }
        .padding(.leading, 22)
        .padding(.trailing, 8)
        .frame(width: 560, height: 56)
        .glass(in: Capsule())
    }

    @ViewBuilder private var input: some View {
        switch model.phase {
        case .listening:
            VStack(alignment: .leading, spacing: 1) {
                Text("I'm all ears…").font(.system(size: 17, weight: .semibold))
                let heard = model.text.isEmpty ? model.listeningLanguage : model.text
                if !heard.isEmpty { Text(heard).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            TextField(placeholder, text: $model.text)
                .textFieldStyle(.plain)
                .font(.system(size: 17, weight: .medium))
                .focused($focused)
                .onSubmit { model.submit() }
                .frame(maxWidth: .infinity)
        }
    }

    private var placeholder: String {
        model.phase == .running ? "Add a correction, or press Esc to stop" : "Describe a task for your Mac"
    }

    @ViewBuilder private var controls: some View {
        if model.isBusy {
            Button(action: model.stop) {
                ZStack {
                    Circle().fill(.white)
                    RoundedRectangle(cornerRadius: 3).fill(Color.black.opacity(0.85)).frame(width: 12, height: 12)
                }
                .frame(width: 38, height: 38)
            }
            .buttonStyle(.plain)
            .help("Stop (Esc)")
        } else {
            Button(action: model.toggleListening) {
                Image(systemName: "waveform")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.white.opacity(0.14)))
            }
            .buttonStyle(.plain)
            .help("Speak a task")
        }
    }

    /// While a run is going (or just ended) one capsule says what it does; otherwise two say which
    /// model serves the MCP tools (with its token quota) and which one plans for the command bar.
    @ViewBuilder private var status: some View {
        if let models = supervisor.health?.models, model.phase == .idle || model.phase == .listening {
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
