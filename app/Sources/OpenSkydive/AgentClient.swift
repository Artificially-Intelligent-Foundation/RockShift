// Client for the service's built-in agent loop (src/agent/):
//   POST /agent {instruction, context?, thread?} -> {run_id, thread_id}
//   POST /agent/steer {run_id?, text, context?} -> {run_id}   (a finished run continues as a new run)
//   POST /agent/stop {run_id?}                 GET /events (SSE, one JSON object per `data:` line)
//   POST /agent/intent {text, spoken?} -> {instruction, reason, voice_feedback?}   (is a voice take meant for the agent?)
// Decoding is tolerant: unknown fields are ignored and a step's target may arrive as `point: [x, y]`
// or as `x`/`y`. Screen points use a top-left origin on the main display.
import Foundation

enum AgentEvent {
    case annotation(runID: String?, shape: String, x: Double, y: Double, width: Double, height: Double, text: String)
    case approval(runID: String?, id: String, action: String, app: String, target: String, summary: String)
    case modelLatency(runID: String?, milliseconds: Int)
    case status(runID: String?, state: String, message: String?)
    case step(runID: String?, agentID: String?, agent: String?, app: String?, action: String?, label: String?, point: CGPoint?, cursorID: String?)
    case text(runID: String?, delta: String)
    /// `code`: "no_model" when signed out with no usable model, "no_plan" when signed in without a trial or plan, "no_agent" in MCP-only mode with no decider attached (src/agent/delegate.js noAgent).
    case final(runID: String?, ok: Bool, text: String, code: String? = nil)
    /// Spoken feedback (src/agent/narrate.js): "start", "steer", "progress", and "final" right after a final event,
    /// with the result card's credit sentences before the answer cut for speech (AgentClient+Speech.swift).
    case speak(runID: String?, kind: String, text: String)
}

/// `refused`: the service will not start it until the user acts; "permission" is a hosted run while the macOS helper
/// lacks Accessibility or Screen Recording (src/agent/permgate.js), refused before any credit is spent.
enum AgentStart { case started(String), unavailable(String), refused(String) }

struct AgentClient {
    let base: URL

    /// `thread` is "new" for a fresh start; nil keeps the server default ("continue").
    func run(_ instruction: String, context: [String: Any]? = nil, thread: String? = nil) async -> AgentStart {
        var body: [String: Any] = ["instruction": instruction]
        if let context { body["context"] = context }
        if let thread { body["thread"] = thread }
        do {
            let (status, json) = try await post("agent", body)
            if status == 404 { return .unavailable(String(ui: "the agent loop is not in this service yet")) }
            if status == 409, let code = json["code"] as? String { return .refused(code) }
            guard (200..<300).contains(status) else { return .unavailable("HTTP \(status)") }
            return .started((json["run_id"] ?? json["id"]) as? String ?? "run")
        } catch {
            return .unavailable(error.localizedDescription)
        }
    }

    /// Joins a running run's inbox, or continues a finished one as a new run on the same thread.
    /// Returns the run that now carries the text, or nil when the service does not know the run.
    @discardableResult
    func steer(_ runID: String?, _ text: String, context: [String: Any]? = nil) async -> String? {
        var body: [String: Any] = ["text": text]
        if let runID { body["run_id"] = runID }
        if let context { body["context"] = context }
        guard let (status, json) = try? await post("agent/steer", body), (200..<300).contains(status) else { return nil }
        return json["run_id"] as? String
    }

    /// Is a voice take meant for the agent? nil while the service is unreachable (the caller waits and
    /// asks again); a service without the check (an older one) or a refusal counts it as an instruction.
    /// With `rewrite`, `text` is the take cleaned up against `vocabulary` (nil from an older service).
    /// `spoken`: what spoken feedback said lately, so its echo is left out; `commandsOnly`: only the voice-command
    /// check, no model. `feedback`: the take was "别说话了" (false) or "打开语音反馈" (true).
    func intent(_ text: String, rewrite: Bool = false, vocabulary: [String] = [], spoken: [String] = [], commandsOnly: Bool = false,
                timeout: TimeInterval = 10) async -> (instruction: Bool, reason: String, text: String?, feedback: Bool?)? {
        var body: [String: Any] = ["text": text, "rewrite": rewrite, "vocabulary": vocabulary]
        if !spoken.isEmpty { body["spoken"] = spoken }
        if commandsOnly { body["commands_only"] = true }
        guard let (status, json) = try? await post("agent/intent", body, timeout: timeout) else { return nil }
        guard (200..<300).contains(status), let instruction = json["instruction"] as? Bool else { return (true, "HTTP \(status)", nil, nil) }
        return (instruction, json["reason"] as? String ?? "", json["text"] as? String, json["voice_feedback"] as? Bool)
    }

    func cursorArrived(runID: String, cursorID: String) async {
        _ = try? await post("agent/cursor-arrived", ["run_id": runID, "cursor_id": cursorID], timeout: 1)
    }

    func approve(runID: String, id: String, allow: Bool) async {
        _ = try? await post("agent/approve", ["run_id": runID, "approval_id": id, "allow": allow])
    }

    func stop(_ runID: String?) async {
        _ = try? await post("agent/stop", runID.map { ["run_id": $0] } ?? [:])
    }

    func post(_ path: String, _ body: [String: Any], timeout: TimeInterval = 10) async throws -> (Int, [String: Any]) {
        var req = URLRequest(url: base.appendingPathComponent(path), timeoutInterval: timeout)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await ControlBroker.session.data(for: req)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        return ((resp as? HTTPURLResponse)?.statusCode ?? 0, json)
    }

    /// Follows GET /events for as long as the task lives, reconnecting after errors or a 404.
    func events() -> AsyncStream<AgentEvent> {
        AsyncStream { continuation in
            let task = Task {
                var lastEventID: String?
                while !Task.isCancelled {
                    do {
                        var req = URLRequest(url: base.appendingPathComponent("events"))
                        req.timeoutInterval = 3600
                        req.setValue("text/event-stream", forHTTPHeaderField: "accept")
                        if let lastEventID, !lastEventID.isEmpty { req.setValue(lastEventID, forHTTPHeaderField: "Last-Event-ID") }
                        let (bytes, resp) = try await ControlBroker.session.bytes(for: req)
                        if (resp as? HTTPURLResponse)?.statusCode == 200 {
                            for try await line in bytes.lines {
                                if line.hasPrefix("id:") { lastEventID = line.dropFirst(3).trimmingCharacters(in: .whitespaces); continue }
                                guard line.hasPrefix("data:") else { continue }
                                let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                                for e in Self.decodeAll(payload) { continuation.yield(e) }
                            }
                        }
                    } catch {}
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func decode(_ payload: String) -> AgentEvent? {
        guard let data = payload.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let type = o["type"] as? String else { return nil }
        let run = (o["run_id"] ?? o["run"]) as? String
        switch type {
        case "annotation":
            guard let shape = o["shape"] as? String else { return nil }
            return .annotation(runID: run, shape: shape, x: o["x"] as? Double ?? 0, y: o["y"] as? Double ?? 0, width: o["width"] as? Double ?? 0, height: o["height"] as? Double ?? 0, text: o["text"] as? String ?? "")
        case "approval":
            guard let id = o["approval_id"] as? String else { return nil }
            return .approval(runID: run, id: id, action: o["name"] as? String ?? "", app: o["app"] as? String ?? "", target: o["target"] as? String ?? "", summary: o["summary"] as? String ?? "")
        case "turn":
            guard let ms = o["first_token_ms"] as? Int, ms >= 0, o["interrupted"] as? Bool != true else { return nil }
            return .modelLatency(runID: run, milliseconds: ms)
        case "status":
            return .status(runID: run, state: (o["state"] ?? o["status"]) as? String ?? "", message: o["message"] as? String)
        case "step":
            let agent = (o["agent"] ?? o["client"]) as? String
            let agentID = (o["agent_id"] as? String) ?? agent ?? run
            return .step(runID: run, agentID: agentID, agent: agent, app: o["app"] as? String,
                         action: (o["action"] ?? o["tool"]) as? String,
                         label: (o["label"] ?? o["description"]) as? String, point: point(o), cursorID: o["cursor_id"] as? String)
        case "text", "delta":
            return .text(runID: run, delta: (o["delta"] ?? o["text"]) as? String ?? "")
        case "final", "done", "answer":
            // code "no_model": signed out with no usable model; "no_plan": signed in without a trial or plan;
            // "no_agent": MCP-only mode with no decider attached (src/agent/delegate.js noAgent). Shown in UI language.
            let code = o["code"] as? String
            let text = (o["text"] ?? o["answer"]) as? String ?? ""
            let ok = o["ok"] as? Bool ?? true
            let said = text
            return .final(runID: run, ok: ok, text: said, code: code)
        default:
            return nil
        }
    }

    private static func point(_ o: [String: Any]) -> CGPoint? {
        if let p = o["point"] as? [Double], p.count == 2 { return CGPoint(x: p[0], y: p[1]) }
        if let x = o["x"] as? Double, let y = o["y"] as? Double { return CGPoint(x: x, y: y) }
        if let t = o["target"] as? [String: Any] { return point(t) }
        // No target point (an element click): the centre of the window it acts in.
        if let f = o["window_frame"] as? [String: Double], let x = f["x"], let y = f["y"], let w = f["width"], let h = f["height"] {
            return CGPoint(x: x + w / 2, y: y + h / 2)
        }
        return nil
    }
}

extension AgentEvent {
    var runID: String? {
        switch self {
        case .annotation(let r, _, _, _, _, _, _), .approval(let r, _, _, _, _, _), .modelLatency(let r, _), .status(let r, _, _), .step(let r, _, _, _, _, _, _, _), .text(let r, _), .final(let r, _, _, _), .speak(let r, _, _): return r
        }
    }
}
