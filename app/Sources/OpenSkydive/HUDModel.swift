// State of the command bar: idle, listening, running (with steer), queued, finished or failed.
// Typing or voice sends an instruction to the agent loop; while a run is going, a new message
// steers it; Esc, the stop button or the stop hotkey stops it.
import Foundation
import CoreGraphics

@MainActor
final class HUDModel: ObservableObject {
    enum Phase: Equatable { case idle, listening, running, queued, finished(Bool), failed(String) }

    @Published var phase: Phase = .idle
    @Published var text = ""
    @Published var levels: [CGFloat] = Array(repeating: 0.12, count: 5)
    @Published var activity = ""
    /// "Listening in <language>" for the current voice take.
    @Published var listeningLanguage = ""
    @Published private(set) var queued: [String] = []
    /// Bumped whenever the bar takes key, so the view puts the caret in the input field.
    @Published var focusRequest = 0

    let supervisor: ServiceSupervisor
    let settings: AppSettings
    var onStep: ((CGPoint?, String) -> Void)?
    var onRunEnded: (() -> Void)?
    var onRunStarted: (() -> Void)?
    private let speech = SpeechInput()
    private var runID: String?
    private var eventsTask: Task<Void, Never>?

    init(supervisor: ServiceSupervisor, settings: AppSettings) {
        self.supervisor = supervisor
        self.settings = settings
        // Instructions queued while the service or its agent loop was unavailable go out once it answers.
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.flushQueue() }
        }
    }

    var client: AgentClient { AgentClient(base: supervisor.baseURL) }
    var isBusy: Bool { phase == .running || phase == .listening }

    // MARK: Sending

    func submit() {
        let instruction = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !instruction.isEmpty else { return }
        text = ""
        if phase == .running, let runID {
            activity = "Steering: \(instruction)"
            Task { await client.steer(runID, instruction) }
            return
        }
        start(instruction)
    }

    private func start(_ instruction: String) {
        phase = .running
        activity = "Planning…"
        NSLog("OpenSkydive: start run (\(instruction.count) chars)")
        followEvents()
        onRunStarted?()
        Task {
            switch await client.run(instruction) {
            case .started(let id):
                runID = id
            case .unavailable(let why):
                queued.append(instruction)
                phase = .queued
                activity = "Queued: \(instruction) (\(why))"
                onRunEnded?()
            }
        }
    }

    private func flushQueue() {
        guard phase == .queued, !queued.isEmpty, supervisor.health != nil else { return }
        start(queued.removeFirst())
    }

    func stop() {
        if phase == .listening { speech.stop(); phase = .idle; return }
        guard phase == .running else { return }
        let id = runID
        Task { await client.stop(id) }
        runID = nil
        phase = .idle
        activity = "Stopped"
        onRunEnded?()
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
        switch event {
        case .status(let run, let state, let message):
            guard mine(run), phase == .running else { return }
            activity = message.map { "\(state.capitalized) · \($0)" } ?? state.capitalized
            if ["stopped", "error", "done"].contains(state) { finish(ok: state == "done", text: message ?? state) }
        case .step(let run, let app, let action, let label, let point):
            guard mine(run) else { return }
            let line = Self.describe(action: action, app: app, label: label)
            activity = line
            onStep?(point, line)
        case .text(let run, let delta):
            guard mine(run), phase == .running else { return }
            activity = String((activity + delta).suffix(120))
        case .final(let run, let ok, let text):
            guard mine(run) else { return }
            finish(ok: ok, text: text)
        }
    }

    /// "Click in TextEdit", or the step's own label when it says more than an element index.
    static func describe(action: String?, app: String?, label: String?) -> String {
        let verb = (action ?? "step").replacingOccurrences(of: "_", with: " ").capitalized
        let place = app.map { " in \($0)" } ?? ""
        guard let label, !label.isEmpty, !label.hasPrefix("element ") else { return verb + place }
        return action == "type" ? "Typing \u{201C}\(label)\u{201D}\(place)" : "\(verb) \u{201C}\(label)\u{201D}\(place)"
    }

    private func mine(_ run: String?) -> Bool { run == nil || runID == nil || run == runID }

    private func finish(ok: Bool, text: String) {
        guard phase == .running else { return }
        runID = nil
        phase = ok ? .finished(true) : .failed(text)
        activity = text.isEmpty ? (ok ? "Done" : "Failed") : text
        onRunEnded?()
    }

    // MARK: Voice

    func toggleListening() {
        if phase == .listening { speech.finishNow(); return }
        phase = .listening
        let locale = SpeechLanguage.locale(for: settings.speechLanguage)
        let doubao = settings.speechEngine == "doubao" ? DoubaoASR.credentials(appID: settings.doubaoAppID) : nil
        if settings.speechEngine == "doubao", doubao == nil {
            phase = .failed("Doubao voice needs an App ID and Access Token in Settings")
            activity = "Doubao voice needs an App ID and Access Token in Settings"
            return
        }
        listeningLanguage = doubao != nil ? "Listening · Doubao (Volcengine)"
            : locale.map { "Listening in \(SpeechLanguage.displayName($0))" } ?? ""
        speech.start(
            locale: locale,
            doubao: doubao,
            onPartial: { [weak self] in self?.text = $0 },
            onLevel: { [weak self] in self?.push(level: $0) },
            onEnd: { [weak self] final, error in
                guard let self else { return }
                if let error { self.phase = .failed(error); self.activity = error; return }
                self.phase = .idle
                if let final, !final.isEmpty { self.text = final; self.submit() }
            })
    }

    private func push(level: CGFloat) {
        levels = Array(levels.dropFirst()) + [max(0.12, min(1, level))]
    }

    // MARK: Previews for scripted screenshots (no audio, no service call)

    func previewListening() {
        phase = .listening
        text = "Open Calculator and add 12 and 44"
        levels = [0.35, 0.8, 0.55, 0.95, 0.45]
    }

    func previewRunning() {
        phase = .running
        activity = "Clicking “+” in Calculator"
        onStep?(nil, activity)
    }
}
