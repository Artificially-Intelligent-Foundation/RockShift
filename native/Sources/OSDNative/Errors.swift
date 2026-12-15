import Foundation

/// Structured error codes returned over the JSON-line socket.
public enum NativeError: Error, LocalizedError {
    case permission(String)      // "accessibility" or "screen-recording"
    case needsFocus(String)
    case notFound(String)
    case invalidArgs(String)
    case unimplemented(String)
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .permission(let kind): return "permission: \(kind)"
        case .needsFocus(let why): return "needs-focus: \(why)"
        case .notFound(let msg): return "not-found: \(msg)"
        case .invalidArgs(let msg): return "invalid-args: \(msg)"
        case .unimplemented(let msg): return "unimplemented: \(msg)"
        case .failed(let msg): return msg
        }
    }
}
