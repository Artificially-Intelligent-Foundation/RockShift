import Foundation

/// Which running process answers for an app query. Several processes can share one bundle id or
/// name: 剪映 (com.lemon.lvpro) runs its main app beside a tray helper and nested service apps
/// with the same id, and the order NSWorkspace lists them in is arbitrary. The user means the one
/// with a Dock icon and windows, so candidates rank by: regular activation policy, then an
/// on-screen window, then not hidden, then list order.
public struct InstanceCandidate: Equatable {
    public let pid: Int32
    public let regular: Bool
    public let hasWindow: Bool
    public let hidden: Bool

    public init(pid: Int32, regular: Bool, hasWindow: Bool, hidden: Bool = false) {
        self.pid = pid
        self.regular = regular
        self.hasWindow = hasWindow
        self.hidden = hidden
    }
}

public enum InstancePick {
    /// Index of the best candidate, or nil for an empty list.
    public static func best(_ candidates: [InstanceCandidate]) -> Int? {
        var bestIndex: Int?
        var bestScore = -1
        for (i, c) in candidates.enumerated() {
            let score = (c.regular ? 4 : 0) + (c.hasWindow ? 2 : 0) + (c.hidden ? 0 : 1)
            if score > bestScore {
                bestScore = score
                bestIndex = i
            }
        }
        return bestIndex
    }
}
