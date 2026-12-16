// Light effects for the command bar: a bright sweep that runs around the output card while a run is
// going, and, while listening, a left-to-right waveform sweep plus a breathing colour glow on the input bar.
import SwiftUI

private let sweepColors: [Color] = [.cyan, .blue, .purple, .pink, .orange]

/// A bright band that travels left to right along the shape's rim and lights the surface under it.
struct RunSweep<S: Shape>: View {
    var shape: S
    var period: Double = 1.3

    var body: some View {
        TimelineView(.animation) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let p = (t / period).truncatingRemainder(dividingBy: 1)
            GeometryReader { geo in
                let w = geo.size.width, band = max(120, w * 0.4)
                let x = -band + (w + band * 2) * p
                let gradient = LinearGradient(colors: [.clear] + sweepColors + [.clear], startPoint: .leading, endPoint: .trailing)
                ZStack {
                    // Rim: a stroke masked to the moving band.
                    shape.stroke(Color.white, lineWidth: 2.5)
                        .overlay(gradient.frame(width: band).offset(x: x - w / 2 + band / 2).blendMode(.sourceAtop))
                        .compositingGroup()
                        .mask(shape.stroke(Color.white, lineWidth: 2.5))
                    // Glow: the same band, soft and wide, inside the shape.
                    gradient.frame(width: band).opacity(0.28).blur(radius: 14)
                        .offset(x: x - w / 2 + band / 2)
                        .mask(shape.fill(Color.white))
                }
                .frame(width: w, height: geo.size.height)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Listening: a breathing colour glow along the bottom edge that follows the mic level, and a bright
/// waveform band sweeping from the left to the right edge.
struct VoiceGlow<S: Shape>: View {
    var shape: S
    var levels: [CGFloat]

    var body: some View {
        TimelineView(.animation) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let level = Double(levels.last ?? 0.12)
            let breath = 0.5 + 0.5 * sin(t * 2.6)
            let p = (t / 1.6).truncatingRemainder(dividingBy: 1)
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                ZStack {
                    // Breathing colour blobs rising from the bottom edge.
                    HStack(spacing: -h * 0.4) {
                        ForEach(0..<sweepColors.count, id: \.self) { i in
                            let wobble = 0.5 + 0.5 * sin(t * 3 + Double(i) * 1.3)
                            Ellipse().fill(sweepColors[i])
                                .frame(width: h * 1.3, height: h * (0.45 + 0.55 * (0.25 * breath + 0.75 * level * wobble)))
                        }
                    }
                    .frame(width: w, height: h, alignment: .bottom)
                    .blur(radius: 12)
                    .opacity(0.55 + 0.35 * breath)
                    // Waveform sweep: a bright band left to right, tall in step with the voice.
                    HStack(alignment: .center, spacing: 3) {
                        ForEach(0..<40, id: \.self) { i in
                            let x = Double(i) / 39
                            let near = max(0, 1 - abs(x - p) * 5)
                            let bar = 3 + (h - 14) * near * (0.25 + 0.75 * level) * (0.6 + 0.4 * sin(Double(i) * 0.9 + t * 9))
                            Capsule().fill(Color.white.opacity(0.15 + 0.8 * near)).frame(width: 3, height: max(3, bar))
                        }
                    }
                    .frame(width: w, height: h)
                    .padding(.horizontal, 14)
                    .blendMode(.plusLighter)
                }
                .frame(width: w, height: h)
            }
            .mask(shape.fill(Color.white))
            .overlay(shape.stroke(LinearGradient(colors: sweepColors, startPoint: .leading, endPoint: .trailing), lineWidth: 1.6)
                .opacity(0.5 + 0.5 * breath).blur(radius: 0.6))
        }
        .allowsHitTesting(false)
    }
}
