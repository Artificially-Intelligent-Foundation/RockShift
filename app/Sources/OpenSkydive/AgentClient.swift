// Client for the service's built-in agent loop (src/agent/):
//   POST /agent {instruction} -> {run_id}      POST /agent/steer {run_id, text}
//   POST /agent/stop {run_id?}                 GET /events (SSE, one JSON object per `data:` line)
// Decoding is tolerant: unknown fields are ignored and a step's target may arrive as `point: [x, y]`
// or as `x`/`y`. Screen points use a top-left origin on the main display.
import Foundation

enum AgentEvent {
    case status(runID: String?, state: String, message: String?)
    case step(runID: String?, app: String?, action: String?, label: String?, point: CGPoint?)
    case text(runID: String?, delta: String)
    case final(runID: String?, ok: Bool, text: String)
}

enum AgentStart { case started(String), unavailable(String) }

struct AgentClient {
    let base: URL

    func run(_ instruction: String) async -> AgentStart {
        do {
            let (status, json) = try await post("agent", ["instruction": instruction])
            if status == 404 { return .unavailable("the agent loop is not in this service yet") }
            guard (200..<300).contains(status) else { return .unavailable("HTTP \(status)") }
            return .started((json["run_id"] ?? json["id"]) as? String ?? "run")
        } catch {
            return .unavailable(error.localizedDescription)
        }
    }

    func steer(_ runID: String, _ text: String) async {
        _ = try? await post("agent/steer", ["run_id": runID, "text": text])
    }

    func stop(_ runID: String?) async {
        _ = try? await post("agent/stop", runID.map { ["run_id": $0] } ?? [:])
    }

    private func post(_ path: String, _ body: [String: Any]) async throws -> (Int, [String: Any]) {
        var req = URLRequest(url: base.appendingPathComponent(path), timeoutInterval: 10)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        return ((resp as? HTTPURLResponse)?.statusCode ?? 0, json)
    }

    /// Follows GET /events for as long as the task lives, reconnecting after errors or a 404.
    func events() -> AsyncStream<AgentEvent> {
        AsyncStream { continuation in
            let task = Task {
                while !Task.isCancelled {
                    do {
                        var req = URLRequest(url: base.appendingPathComponent("events"))
                        req.timeoutInterval = 3600
                        req.setValue("text/event-stream", forHTTPHeaderField: "accept")
                        let (bytes, resp) = try await URLSession.shared.bytes(for: req)
                        if (resp as? HTTPURLResponse)?.statusCode == 200 {
                            for try await line in bytes.lines {
                                guard line.hasPrefix("data:") else { continue }
                                let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                                if let e = Self.decode(payload) { continuation.yield(e) }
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
        case "status":
            return .status(runID: run, state: (o["state"] ?? o["status"]) as? String ?? "", message: o["message"] as? String)
        case "step":
            return .step(runID: run, app: o["app"] as? String, action: (o["action"] ?? o["tool"]) as? String,
                         label: (o["label"] ?? o["description"]) as? String, point: point(o))
        case "text", "delta":
            return .text(runID: run, delta: (o["delta"] ?? o["text"]) as? String ?? "")
        case "final", "done", "answer":
            return .final(runID: run, ok: o["ok"] as? Bool ?? true, text: (o["text"] ?? o["answer"]) as? String ?? "")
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
