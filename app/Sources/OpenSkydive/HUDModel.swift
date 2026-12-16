// State of the command bar. The run phase (idle, running, queued, finished, failed) and listening
// are independent, so a run keeps receiving events while the user speaks. Text sent while a run is
// going steers it; after a run ends it continues the same thread until the user starts a new task
// (⌘N). Esc, the stop button or the stop hotkey stops listening first, then the run.
import Foundation
import CoreGraphics

@MainActor
final class HUDModel: ObservableObject {
    enum Phase: Equatable { case idle, running, queued, finished(Bool), failed(String) }
    /// What the next message does: steer the run, continue the last one, or start afresh.
    enum Mode: Equatable { case fresh, steer, continueLast }

    @Published var phase: Phase = .idle
    @Published var isListening = false
    @Published var text = ""
    @Published var levels: [CGFloat] = Array(repeating: 0.12, count: 5)
    @Published var activity = ""
    /// What the run did, newest last: the output card shows it when expanded. Reset by each new run.
    @Published private(set) var transcript: [String] = []
    /// The output card is open downward (HUDController grows the panel to match).
    @Published var expanded = false
    private var streaming = false
    /// Under "I'm all ears…": the language, or what became of the last take (sent or left out).
    @Published var listeningLanguage = ""
    @Published private(set) var queued: [String] = []
    /// Bumped whenever the bar takes key, so the view puts the caret in the input field.
    @Published var focusRequest = 0
    /// The last run of the current thread; the next message continues it unless `startFresh`.
    @Published private(set) var lastRunID: String?
    /// Set by "New task": the next message starts a new thread (replacing a running task).
    @Published private(set) var startFresh = false

    let supervisor: ServiceSupervisor
    let settings: AppSettings
    /// `(agentID, agentName, screenPoint, stepDescription)` for every acting agent.
    var onStep: ((String, String, CGPoint?, String) -> Void)?
    /// Passes the active agent id for this command bar's run when it finishes.
    var onRunEnded: ((String?) -> Void)?
    var onRunStarted: (() -> Void)?
    let voice = VoiceSession()
    private var runID: String?
    private var activeAgentID: String?
    /// Corrections typed after a run was requested but before its run_id arrived.
    private var pending: [(text: String, context: [String: Any]?)] = []
    /// Runs that ended here; their late events must not touch the run that follows.
    private var ended: Set<String> = []
    /// Runs other clients started while the bar had none of its own (the service is shared).
    private var foreign: Set<String> = []
    /// What was under the pointer when the user started speaking or opened the bar.
    var pointer: PointerContext?
    private var eventsTask: Task<Void, Never>?

    init(supervisor: ServiceSupervisor, settings: AppSettings) {
        self.supervisor = supervisor
        self.settings = settings
        // Instructions queued while the service or its agent loop was unavailable go out once it answers.
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.flushQueue() }
        }
        // Subscribe to /events on launch so direct MCP agents show their cursors even before the bar opens.
        followEvents()
    }

    var client: AgentClient { AgentClient(base: supervisor.baseURL) }
    var isBusy: Bool { phase == .running || isListening }

    var mode: Mode {
        if startFresh { return .fresh }
        if phase == .running { return .steer }
        return lastRunID != nil ? .continueLast : .fresh
    }

    /// Notes what is under the pointer now, unless the pointer is over the bar itself.
    func capturePointer() {
        if let ctx = PointerContext.capture() { pointer = ctx }
    }

    // MARK: Sending

    /// Sends the field, or `said` (a voice take) while the field keeps showing the next take.
    func submit(_ said: String? = nil) {
        let instruction = (said ?? text).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !instruction.isEmpty else { return }
        if said == nil { text = "" }
        let context = pointer?.json
        pointer = nil
        switch mode {
        case .steer:
            activity = "Steering: \(instruction)"
            note(activity)
            if let runID {
                Task { await client.steer(runID, instruction, context: context) }
            } else {
                pending.append((instruction, context))
            }
        case .continueLast:
            begin("Continuing: \(instruction)")
            let last = lastRunID
            Task {
                if let id = await client.steer(last, instruction, context: context) { started(id); return }
                // The service no longer knows that run (it restarted): continue its thread instead.
                await request(instruction, context: context, thread: nil)
            }
        case .fresh:
            let thread = startFresh ? "new" : nil
            startFresh = false
            begin("Planning…")
            Task { await request(instruction, context: context, thread: thread) }
        }
    }

    /// Starts a new task on the next message; the current thread's history is left behind, and so
    /// is any text left in the field (an earlier, unsent instruction): a new task starts empty.
    func newTask() {
        startFresh = true
        lastRunID = nil
        text = ""
        if phase != .running && phase != .queued { phase = .idle; activity = ""; expanded = false }
        focusRequest += 1
    }

    private func begin(_ line: String) {
        // A run this one replaces (a new task while running) must not finish it with its late events.
        if let runID { ended.insert(runID) }
        pending.removeAll()
        phase = .running
        runID = nil
        activity = line
        transcript = [line]
        streaming = false
        expanded = false
        NSLog("OpenSkydive: \(line.prefix(12)) run")
        followEvents()
        onRunStarted?()
    }

    private func request(_ instruction: String, context: [String: Any]?, thread: String?) async {
        switch await client.run(instruction, context: context, thread: thread) {
        case .started(let id):
            started(id)
        case .unavailable(let why):
            guard phase == .running, runID == nil else { return }
            queued.append(instruction)
            pending.removeAll()
            phase = .queued
            activity = "Queued: \(instruction) (\(why))"
            onRunEnded?(activeAgentID)
            activeAgentID = nil
        }
    }

    /// The service answered with the run's id: corrections typed meanwhile go to it as steers.
    private func started(_ id: String) {
        guard phase == .running, runID == nil else {
            // The run already ended (its events beat the HTTP answer): it is the one to continue.
            if phase != .running { lastRunID = startFresh ? nil : id }
            return
        }
        ended.remove(id)
        runID = id
        let queuedSteers = pending
        pending.removeAll()
        for p in queuedSteers { Task { await client.steer(id, p.text, context: p.context) } }
    }

    private func flushQueue() {
        guard phase == .queued, !queued.isEmpty, supervisor.health != nil else { return }
        text = queued.removeFirst()
        phase = .idle
        submit()
    }

    func stop() {
        if isListening { endVoice(send: false); return }
        guard phase == .running else { return }
        let id = runID
        Task { await client.stop(id) }
        markEnded(id)
        pending.removeAll()
        phase = .idle
        activity = "Stopped"
        note(activity)
        expanded = false
        onRunEnded?(activeAgentID)
        activeAgentID = nil
    }

    /// Adds a line to the transcript (skipping a repeat) and ends any streamed text line.
    private func note(_ line: String) {
        streaming = false
        guard transcript.last != line else { return }
        transcript.append(line)
        if transcript.count > 80 { transcript.removeFirst(transcript.count - 80) }
    }

    private func markEnded(_ id: String?) {
        guard let id else { return }
        ended.insert(id)
        if !startFresh { lastRunID = id }
        runID = nil
    }

    // MARK: Events

    private func followEvents() {
        guard eventsTask == nil else { return }
        let stream = client.events()
        eventsTask = Task { [weak self] in
            for await event in stream { self?.handle(event) }
        }
    }

    private func handle(_ event: AgentEvent) {
        // Step events drive the on-screen cursors for every agent, including direct MCP clients and
        // runs started by other callers; only this bar's own active run updates `activity`.
        if case .step(let run, let agentID, let agent, let app, let action, let label, let point) = event {
            let line = Self.describe(action: action, app: app, label: label)
            let name = Self.displayAgent(agent)
            let key = agentID ?? name
            if let run, phase != .running, run != runID, run != lastRunID, !ended.contains(run) {
                foreign.insert(run)
                if foreign.count > 200 { foreign.removeAll() }
            } else if let run, mine(run), phase == .running {
                activeAgentID = key
                activity = line
                note(line)
            }
            onStep?(key, name, point, line)
            return
        }
        if phase != .running, let run = event.runID, run != runID, run != lastRunID, !ended.contains(run) {
            foreign.insert(run)
            if foreign.count > 200 { foreign.removeAll() }
            return
        }
        switch event {
        case .status(let run, let state, let message):
            guard mine(run), phase == .running else { return }
            if ["stopped", "error", "done"].contains(state) { finish(run, ok: state == "done", text: message ?? state); return }
            guard !activity.hasPrefix("Steering: ") || message != "steered" else { return }
            activity = message.map { "\(state.capitalized) · \($0)" } ?? state.capitalized
            note(activity)
        case .step:
            break
        case .text(let run, let delta):
            guard mine(run), phase == .running else { return }
            activity = String((activity + delta).suffix(120))
            if streaming, !transcript.isEmpty { transcript[transcript.count - 1] += delta } else { transcript.append(delta); streaming = true }
        case .final(let run, let ok, let text):
            guard mine(run) else { return }
            finish(run, ok: ok, text: text)
        }
    }

    static func displayAgent(_ raw: String?) -> String {
        let s = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty || s == "unknown" { return "MCP Agent" }
        let base = s.split(separator: "/", maxSplits: 1).first.map(String.init)?.lowercased() ?? s.lowercased()
        switch base {
        case "claude-code", "claude-code-channel", "claude": return "Claude Code"
        case "codex", "codex-cli", "openai-codex": return "Codex"
        case "grok", "grok-cli": return "Grok"
        case "grok-bot": return "Grok Bot"
        case "workbuddy", "work-buddy": return "WorkBuddy"
        case "doubao", "doubao-work": return "Doubao"
        case "dsh", "dsh-mcp-client", "deepseek-harness": return "DeepSeek"
        case "opencode", "opencode-cli": return "OpenCode"
        case "omp", "omp-coding-agent", "oh-my-pi": return "Oh My Pi"
        case "openclaw", "openclaw-bundle-mcp", "openclaw-mcp": return "OpenClaw"
        case "hermes", "hermes-agent": return "Hermes"
        case "cindy", "cindy-desktop": return "Cindy"
        case "antigravity", "agy": return "Antigravity"
        default: return s
        }
    }

    /// "Click in TextEdit", or the step's own label when it says more than an element index.
    static func describe(action: String?, app: String?, label: String?) -> String {
        let verb = (action ?? "step").replacingOccurrences(of: "_", with: " ").capitalized
        let place = app.map { " in \($0)" } ?? ""
        guard let label, !label.isEmpty, !label.hasPrefix("element ") else { return verb + place }
        return action == "type" ? "Typing \u{201C}\(label)\u{201D}\(place)" : "\(verb) \u{201C}\(label)\u{201D}\(place)"
    }

    /// An event belongs to the current run; before its id is known, any run that has not ended here.
    private func mine(_ run: String?) -> Bool {
        guard let run else { return true }
        if let runID { return run == runID }
        return !ended.contains(run) && !foreign.contains(run) && run != lastRunID
    }

    private func finish(_ run: String?, ok: Bool, text: String) {
        guard phase == .running else { return }
        markEnded(runID ?? run)
        phase = ok ? .finished(true) : .failed(text)
        activity = text.isEmpty ? (ok ? "Done" : "Failed") : text
        note(activity)
        onRunEnded?(activeAgentID)
        activeAgentID = nil
        // Corrections typed before the run's id arrived, for a run that ended that fast.
        guard !pending.isEmpty else { return }
        let rest = pending
        pending.removeAll()
        self.text = rest.map(\.text).joined(separator: "\n")
        pointer = nil
        submit()
    }

    // MARK: Previews for scripted screenshots (no audio, no service call)

    func previewListening() {
        isListening = true
        text = "Open Calculator and add 12 and 44"
        levels = [0.35, 0.8, 0.55, 0.95, 0.45]
    }

    func previewRunning() {
        phase = .running
        activity = "Clicking “+” in Calculator"
        onStep?("preview-claude", "Claude Code", nil, activity)
    }
}
