// On-screen agent cursors: one click-through small rounded pointer with an agent-name tag per
// active agent. Several agents can operate on screen at once, each moving independently and
// disappearing a few seconds after its last step. The real pointer never moves.
import AppKit
import SwiftUI

@MainActor
final class CursorCompanion {
    private var cursors: [String: AgentCursor] = [:]
    private let idleTimeout: Double = 3.5

    /// Moves or creates the cursor for `id` so its pointer tip lands on `point` (top-left main-screen points).
    func follow(id: String, agent: String, point: CGPoint?, label: String) {
        let cursor = cursors[id] ?? makeCursor(id: id, agent: agent)
        cursor.follow(agent: agent, point: point, idleTimeout: idleTimeout)
    }

    /// Shortens the dismiss timer for one agent's cursor without disturbing other active agents.
    func dismiss(id: String, after seconds: Double) {
        cursors[id]?.dismiss(after: seconds)
    }

    /// For scripted screenshots: show two distinct agent cursors at once.
    func preview() {
        guard let screen = NSScreen.main else { return }
        let top = (NSScreen.screens.first?.frame.height ?? screen.frame.height) - screen.visibleFrame.maxY
        follow(id: "preview-claude", agent: "Claude Code", point: CGPoint(x: screen.visibleFrame.midX - 60, y: top + 200), label: "")
        follow(id: "preview-codex", agent: "Codex", point: CGPoint(x: screen.visibleFrame.midX + 80, y: top + 240), label: "")
    }

    private func makeCursor(id: String, agent: String) -> AgentCursor {
        let index = cursors.count
        let cursor = AgentCursor(agent: agent, color: Self.accentColor(for: agent), slot: index) { [weak self] in
            self?.cursors.removeValue(forKey: id)
        }
        cursors[id] = cursor
        return cursor
    }

    /// Distinct, readable pill colour per agent name so simultaneous cursors stay easy to tell apart.
    static func accentColor(for agent: String) -> Color {
        switch agent.lowercased() {
        case "claude code": return Color(red: 0.85, green: 0.45, blue: 0.32)
        case "codex": return Color(red: 0.08, green: 0.62, blue: 0.48)
        case "grok", "grok bot": return Color(red: 0.34, green: 0.39, blue: 0.85)
        case "workbuddy": return Color(red: 0.16, green: 0.46, blue: 0.88)
        case "doubao": return Color(red: 0.07, green: 0.58, blue: 0.84)
        case "deepseek": return Color(red: 0.29, green: 0.36, blue: 0.88)
        default:
            let palette: [Color] = [
                Color(red: 0.16, green: 0.46, blue: 0.88),
                Color(red: 0.56, green: 0.32, blue: 0.82),
                Color(red: 0.08, green: 0.60, blue: 0.56),
                Color(red: 0.84, green: 0.44, blue: 0.24),
                Color(red: 0.78, green: 0.28, blue: 0.46),
                Color(red: 0.24, green: 0.54, blue: 0.32),
            ]
            let hash = agent.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
            return palette[abs(hash) % palette.count]
        }
    }
}

private final class CursorPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
private final class AgentCursor {
    private let panel: CursorPanel
    private let state: AgentCursorState
    private let slot: Int
    private let onDismiss: () -> Void
    private var hideWork: DispatchWorkItem?

    static let size = NSSize(width: 210, height: 64)
    /// Pointer tip offset from the panel's top-left corner (matches AgentCursorView layout).
    static let tipOffset = CGPoint(x: 9, y: 9)

    init(agent: String, color: Color, slot: Int, onDismiss: @escaping () -> Void) {
        self.state = AgentCursorState(agent: agent, accent: color)
        self.slot = slot
        self.onDismiss = onDismiss
        panel = CursorPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: AgentCursorView(state: state))
    }

    func follow(agent: String, point: CGPoint?, idleTimeout: Double) {
        state.agent = agent
        if let point {
            let flippedY = (NSScreen.screens.first?.frame.height ?? 0) - point.y
            move(to: NSPoint(x: point.x, y: flippedY))
        } else if !panel.isVisible {
            let m = NSEvent.mouseLocation
            let step = CGFloat(slot % 4)
            move(to: NSPoint(x: m.x + 36 + step * 24, y: m.y - 36 - step * 28))
        }
        panel.orderFrontRegardless()
        dismiss(after: idleTimeout)
    }

    /// Places the pointer tip on `p` (AppKit bottom-left coordinates).
    private func move(to p: NSPoint) {
        let origin = NSPoint(x: p.x - Self.tipOffset.x, y: p.y - Self.size.height + Self.tipOffset.y)
        let frame = NSRect(origin: origin, size: Self.size)
        if panel.isVisible {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.28
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
    }

    func dismiss(after seconds: Double) {
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.panel.orderOut(nil)
            self.onDismiss()
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}

private final class AgentCursorState: ObservableObject {
    @Published var agent: String
    let accent: Color
    init(agent: String, accent: Color) {
        self.agent = agent
        self.accent = accent
    }
}

/// Small rounded-triangle pointer (tip at top-left, soft rounded corners, subtle concave tail).
private struct AgentPointerShape: Shape {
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

/// Pointer colours per system appearance: white by day (light mode), near-black by night (dark mode).
/// Each keeps a contrasting hairline so it stays visible on content of its own colour.
private struct PointerStyle {
    let fill: Color
    let edge: Color
    let shadow: Color

    static func forScheme(_ scheme: ColorScheme) -> PointerStyle {
        scheme == .dark
            ? PointerStyle(fill: Color(white: 0.09), edge: .white.opacity(0.62), shadow: .black.opacity(0.45))
            : PointerStyle(fill: .white, edge: .black.opacity(0.22), shadow: .black.opacity(0.32))
    }
}

private struct AgentCursorView: View {
    @ObservedObject var state: AgentCursorState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let style = PointerStyle.forScheme(scheme)
        ZStack(alignment: .topLeading) {
            AgentPointerShape()
                .fill(style.fill)
                .overlay(AgentPointerShape().stroke(style.edge, lineWidth: 0.75))
                .frame(width: 22, height: 23)
                .shadow(color: style.shadow, radius: 2.5, x: 0, y: 1.5)
                .offset(x: 6, y: 6)

            if !state.agent.isEmpty {
                Text(state.agent)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(state.accent, in: Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.28), lineWidth: 0.6))
                    .shadow(color: .black.opacity(0.28), radius: 3, x: 0, y: 1.5)
                    .frame(maxWidth: 168, alignment: .leading)
                    .offset(x: 24, y: 24)
            }
        }
        .frame(width: AgentCursor.size.width, height: AgentCursor.size.height, alignment: .topLeading)
    }
}
