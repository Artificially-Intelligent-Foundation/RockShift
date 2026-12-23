import SwiftUI

/// A translucent marker centered on the action location.
struct AgentCursorGlyph: View {
    let agent: String
    let accent: Color
    var fill: AnyShapeStyle? = nil
    var glowIntensity: Double = 1.0
    var pointerTilt: Double = 0

    var pressed = false

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(.white.opacity(0.55), lineWidth: 1.5)
                .scaleEffect(1.4)
                .opacity(pressed ? 1 : 0)
            Circle()
                .fill((pressed ? Color.white : Color.gray).opacity(0.76))
                .overlay { Circle().strokeBorder(.white.opacity(0.72), lineWidth: 1) }
                .shadow(color: .black.opacity(0.55), radius: 2)
                .scaleEffect(pressed ? 0.72 : 1)
        }
        .frame(width: 26, height: 26)
        .animation(.easeInOut(duration: 0.12), value: pressed)
        .offset(x: -4, y: -4)
    }
}
