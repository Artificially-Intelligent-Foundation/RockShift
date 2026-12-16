// The agent cursor's look, shared by the on-screen companion (CursorCompanion) and the onboarding demo:
// a small rounded pointer filled with the agent's accent colour, with the agent's name on a capsule of the same colour.
// The pointer tip sits 9 points right of and below the view's top-left corner.
import SwiftUI

/// Small rounded-triangle pointer (tip at top-left, soft rounded corners, subtle concave tail).
struct AgentPointerShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let pt = { (x: CGFloat, y: CGFloat) in CGPoint(x: rect.minX + x * w, y: rect.minY + y * h) }
        var p = Path()
        p.move(to: pt(0.24, 0.08))
        p.addLine(to: pt(0.78, 0.26))
        p.addCurve(to: pt(0.76, 0.54), control1: pt(0.95, 0.32), control2: pt(0.94, 0.49))
        p.addQuadCurve(to: pt(0.55, 0.72), control: pt(0.60, 0.58))
        p.addCurve(to: pt(0.23, 0.78), control1: pt(0.49, 0.94), control2: pt(0.30, 0.95))
        p.addLine(to: pt(0.06, 0.25))
        p.addCurve(to: pt(0.24, 0.08), control1: pt(0.01, 0.11), control2: pt(0.11, 0.03))
        p.closeSubpath()
        return p
    }
}

/// Pointer edge and shadow per system appearance; the fill is the agent's accent, matching its name tag.
/// A light hairline keeps the coloured pointer visible on content of a similar colour.
struct PointerStyle {
    let edge: Color
    let shadow: Color

    static func forScheme(_ scheme: ColorScheme) -> PointerStyle {
        scheme == .dark
            ? PointerStyle(edge: .white.opacity(0.62), shadow: .black.opacity(0.45))
            : PointerStyle(edge: .white.opacity(0.85), shadow: .black.opacity(0.32))
    }
}

/// The pointer and its name tag, laid out from the top-left corner (tip at 9, 9).
struct AgentCursorGlyph: View {
    let agent: String
    let accent: Color
    /// Optional multi-colour fill for the pointer and name tag; nil fills with `accent`.
    var fill: AnyShapeStyle? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let style = PointerStyle.forScheme(scheme)
        ZStack(alignment: .topLeading) {
            AgentPointerShape()
                .fill(fill ?? AnyShapeStyle(accent))
                .overlay(AgentPointerShape().stroke(style.edge, lineWidth: 0.75))
                .frame(width: 22, height: 23)
                .shadow(color: style.shadow, radius: 2.5, x: 0, y: 1.5)
                .offset(x: 6, y: 6)

            if !agent.isEmpty {
                Text(agent)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(fill ?? AnyShapeStyle(accent), in: Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.28), lineWidth: 0.6))
                    .shadow(color: .black.opacity(0.28), radius: 3, x: 0, y: 1.5)
                    .frame(maxWidth: 168, alignment: .leading)
                    .offset(x: 24, y: 24)
            }
        }
    }
}
