import Foundation

/// Snapshot-scoped element token (`"<capture_id>:<index>"`, e.g. `"c7:17"`).
/// Binds an element index to the exact `ax` snapshot that produced it so a stale click or scroll
/// after the tree was re-dumped fails cleanly instead of hitting the wrong element.
public enum CaptureToken {
    public struct Parsed: Equatable, Sendable {
        public let captureId: String
        public let index: Int
        public init(captureId: String, index: Int) {
            self.captureId = captureId
            self.index = index
        }
    }

    public static func format(captureId: String, index: Int) -> String {
        "\(captureId):\(index)"
    }

    /// Parses `"c<digits>:<digits>"` into `(captureId, index)`; returns `nil` for any other string.
    public static func parse(_ raw: String) -> Parsed? {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard let colon = trimmed.firstIndex(of: ":") else { return nil }
        let cap = String(trimmed[..<colon])
        let idxStr = String(trimmed[trimmed.index(after: colon)...])
        guard cap.hasPrefix("c"), cap.count > 1,
              cap.dropFirst().allSatisfy(\.isASCII), cap.dropFirst().allSatisfy(\.isNumber),
              !idxStr.isEmpty, idxStr.allSatisfy(\.isASCII), idxStr.allSatisfy(\.isNumber),
              let idx = Int(idxStr) else {
            return nil
        }
        return Parsed(captureId: cap, index: idx)
    }
}
