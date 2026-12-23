import Foundation

enum CloudFallbackText {
    static func wrap(_ answer: String, ok: Bool, fallback: [String: Any]?, billing: [String: Any]?) -> String {
        guard !ok, let reason = fallback?["reason"] as? String else { return answer }
        let from = fallback?["from"] as? String ?? String(ui: "The model")
        let message: String
        switch reason {
        case "quota": message = String(ui: "\(from) is out of quota or balance.")
        case "key": message = String(ui: "The key for \(from) is invalid or not allowed.")
        case "model": message = String(ui: "The service does not know the model name \(from).")
        case "busy": message = String(ui: "\(from) kept saying it is busy (rate limited).")
        case "timeout": message = String(ui: "\(from) did not answer in time (timed out).")
        case "local": message = String(ui: "The local model server for \(from) is not running.")
        case "network": message = String(ui: "\(from) could not be reached (no network connection).")
        default: message = String(ui: "\(from) returned an error without saying why.")
        }
        return answer.isEmpty ? message : "\(message)\n\(answer)"
    }
}
