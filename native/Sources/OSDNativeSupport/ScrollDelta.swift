import Foundation

/// Pure pixel-delta planner for SkyLight background wheel scroll (`Pointer/SkyLightScroll.swift`).
/// Splits a directional page scroll into smooth ticks so WKWebView, Tauri and Chromium views
/// treat it like trackpad/wheel input rather than a single oversized jump.
public enum ScrollDelta {
    public struct Tick: Equatable, Sendable {
        public let dx: Int32
        public let dy: Int32
        public init(dx: Int32, dy: Int32) {
            self.dx = dx
            self.dy = dy
        }
    }

    /// Standard page distance in points/pixels for a single `pages = 1.0` scroll.
    public static let pixelsPerPage: Double = 360.0
    public static let maxTickPixels: Double = 60.0

    /// Returns ordered `(dx, dy)` wheel ticks for `direction` ("up"|"down"|"left"|"right") and `pages`.
    /// macOS `CGEvent(scrollWheelEvent2Source:)` uses negative `dy` to scroll the viewport down
    /// and negative `dx` to scroll the viewport right.
    public static func plan(direction: String, pages: Double) -> [Tick] {
        let clampedPages = max(0.1, min(10.0, pages))
        let total = Int((clampedPages * pixelsPerPage).rounded())
        let steps = max(1, Int((Double(total) / maxTickPixels).rounded(.up)))
        let dir = direction.lowercased()
        let sign: Int32 = (dir == "up" || dir == "left") ? 1 : -1
        let horizontal = (dir == "left" || dir == "right")

        var out: [Tick] = []
        out.reserveCapacity(steps)
        var remaining = total
        for i in 0..<steps {
            let left = steps - i
            let mag = Int32((remaining + left - 1) / left)
            remaining -= Int(mag)
            let signed = sign * mag
            out.append(horizontal ? Tick(dx: signed, dy: 0) : Tick(dx: 0, dy: signed))
        }
        return out
    }
}
