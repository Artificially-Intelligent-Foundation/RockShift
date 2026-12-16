// The command bar's light: a soft rainbow mound that breathes along the bottom edge, with a thin
// rainbow line on the rim. Listening drives it with the mic level; a running task breathes it gently.
import SwiftUI

private let glowColors: [Color] = [
    Color(red: 0.36, green: 0.34, blue: 0.95), Color(red: 0.20, green: 0.62, blue: 0.95),
    Color(red: 0.25, green: 0.85, blue: 0.55), Color(red: 0.98, green: 0.80, blue: 0.30),
    Color(red: 0.98, green: 0.45, blue: 0.45), Color(red: 0.95, green: 0.35, blue: 0.75),
]

struct BottomGlow<S: Shape>: View {
    var shape: S
    /// 0...1 loudness, or nil for the gentle idle breath of a running task.
    var level: CGFloat?

    var body: some View {
        TimelineView(.animation) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let breath = 0.5 + 0.5 * sin(t * 2.4)
            let energy = level.map { Double($0) } ?? (0.35 + 0.25 * breath)
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height, n = glowColors.count
                ZStack(alignment: .bottom) {
                    ForEach(0..<n, id: \.self) { i in
                        let x = (Double(i) + 0.5) / Double(n)
                        let bell = exp(-pow((x - 0.5) / 0.28, 2))
                        let wobble = 0.55 + 0.45 * sin(t * 2.2 + Double(i) * 1.4)
                        let height = h * (0.18 + 0.9 * bell * (0.3 + 0.7 * energy * wobble))
                        Ellipse().fill(glowColors[i])
                            .frame(width: w * 0.34, height: height * 1.6)
                            .position(x: w * (x + 0.04 * sin(t * 0.9 + Double(i))), y: h - height * 0.25 + h * 0.35)
                    }
                }
                .frame(width: w, height: h)
                .blur(radius: 13)
                .opacity(0.55 + 0.4 * (level == nil ? breath : energy))
            }
            .mask(shape.fill(Color.white))
            .overlay(
                shape.stroke(LinearGradient(colors: glowColors, startPoint: .leading, endPoint: .trailing), lineWidth: 1.6)
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0.6), .init(color: .white, location: 1)],
                                         startPoint: .top, endPoint: .bottom))
                    .opacity(0.45 + 0.5 * (level == nil ? breath : energy))
            )
        }
        .allowsHitTesting(false)
    }
}

/// The light of a running task (used by the output card): the same mound, breathing gently.
struct RunSweep<S: Shape>: View {
    var shape: S
    var body: some View { BottomGlow(shape: shape, level: nil) }
}

/// Listening: the mound follows the mic level.
struct VoiceGlow<S: Shape>: View {
    var shape: S
    var levels: [CGFloat]
    var body: some View { BottomGlow(shape: shape, level: levels.last ?? 0.12) }
}
