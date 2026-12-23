// Click-through cursor markers that follow agent actions.
import AppKit
import SwiftUI

@MainActor
final class CursorCompanion {
    private var cursors: [String: AgentCursor] = [:]
    private let idleTimeout: Double = 3.5
    static var lastPosition: NSPoint?
    private static let clickSound = Bundle.main.url(forResource: "button_click", withExtension: "wav")
        .flatMap { NSSound(contentsOf: $0, byReference: true) }

    static func playClick() {
        clickSound?.stop()
        clickSound?.play()
    }

    /// Moves or creates the cursor for `id` so its pointer tip lands on `point` (top-left main-screen points).
    func follow(id: String, agent: String, point: CGPoint?, label: String, keepVisible: Bool = false) {
        if keepVisible, point == nil, cursors[id] == nil { return }
        let cursor = cursors[id] ?? makeCursor(id: id, agent: agent)
        cursor.follow(agent: agent, point: point, idleTimeout: keepVisible ? nil : idleTimeout)
    }

    func click(id: String, arrived: @escaping () -> Void) { cursors[id]?.click(arrived: arrived) }

    /// Shortens the dismiss timer for one agent's cursor without disturbing other active agents.
    func dismiss(id: String, after seconds: Double) {
        cursors[id]?.dismiss(after: seconds)
    }

    /// For scripted screenshots: one cursor per agent family, plus a second Claude cursor that
    /// shows the fallback colour when a theme colour is already on screen.
    func preview() {
        guard let screen = NSScreen.main else { return }
        let top = (NSScreen.screens.first?.frame.height ?? screen.frame.height) - screen.visibleFrame.maxY
        let agents = ["Claude Code", "DeepSeek", "Codex", "WorkBuddy", "Grok Bot", "Claude Code · plan 2"]
        for (i, agent) in agents.enumerated() {
            let point = CGPoint(x: screen.visibleFrame.midX - 260 + CGFloat(i % 3) * 200, y: top + 200 + CGFloat(i / 3) * 90)
            follow(id: "preview-\(i)", agent: agent, point: point, label: "")
        }
    }

    private func makeCursor(id: String, agent: String) -> AgentCursor {
        let index = cursors.count
        let tint = CursorTint.assign(agent: agent, taken: cursors.values.map(\.tint))
        let cursor = AgentCursor(agent: agent, tint: tint, slot: index) { [weak self] in
            self?.cursors.removeValue(forKey: id)
        }
        cursors[id] = cursor
        return cursor
    }

    /// The agent's colour when it is alone on screen (its theme colour); see CursorTint.
    static func accentColor(for agent: String) -> Color {
        CursorTint.preferred(for: agent).color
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
    let tint: CursorTint
    private let onDismiss: () -> Void
    private var hideWork: DispatchWorkItem?
    private var cleanupWork: DispatchWorkItem?
    private var motionTimer: Timer?
    private var moving = false
    private var clickArrival: (() -> Void)?
    private var releaseWork: DispatchWorkItem?

    static let glyphSize = NSSize(width: 210, height: 64)
    /// Transparent margin around the marker.
    static let pad: CGFloat = 32
    static let size = NSSize(width: glyphSize.width + pad * 2, height: glyphSize.height + pad * 2)
    /// Pointer tip offset from the panel's top-left corner (matches AgentCursorView layout).
    static let tipOffset = CGPoint(x: pad + 9, y: pad + 9)
    static let disappearDuration: Double = 0.42

    init(agent: String, tint: CursorTint, slot: Int, onDismiss: @escaping () -> Void) {
        let color = tint.color
        self.tint = tint
        let seed = Double(slot) * 1.73 + Double(abs(agent.hashValue % 100)) * 0.0628
        let state = AgentCursorState(agent: agent, accent: color, phaseSeed: seed)
        state.fill = tint.gradient == nil ? nil : tint.fill
        self.state = state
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
        panel.contentView = NSHostingView(rootView: LocalizedRoot { AgentCursorView(state: state) })
    }

    func follow(agent: String, point: CGPoint?, idleTimeout: Double?) {
        hideWork?.cancel()
        cleanupWork?.cancel()
        state.agent = agent
        let wasVisible = panel.isVisible
        if let point {
            if !wasVisible {
                let initial = NSEvent.mouseLocation
                panel.setFrameOrigin(NSPoint(x: initial.x - Self.tipOffset.x,
                                             y: initial.y - Self.size.height + Self.tipOffset.y))
                panel.orderFrontRegardless()
            }
            let flippedY = (NSScreen.screens.first?.frame.height ?? 0) - point.y
            move(to: NSPoint(x: point.x, y: flippedY))
        } else if !wasVisible {
            let m = NSEvent.mouseLocation
            let step = CGFloat(slot % 4)
            move(to: NSPoint(x: m.x + 36 + step * 24, y: m.y - 36 - step * 28))
        }
        if !wasVisible {
            panel.orderFrontRegardless()
            // Commit the initial frame before fading in.
            panel.layoutIfNeeded()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.state.presence == .hidden else { return }
                self.state.presence = .visible
            }
        } else if state.presence != .visible {
            state.presence = .visible
        }
        if let idleTimeout { dismiss(after: idleTimeout) }
    }

    /// Places the pointer tip on `p` (AppKit bottom-left coordinates).
    private func move(to p: NSPoint) {
        let origin = NSPoint(x: p.x - Self.tipOffset.x, y: p.y - Self.size.height + Self.tipOffset.y)
        motionTimer?.invalidate()
        motionTimer = nil
        moving = false
        clickArrival = nil
        let start = panel.frame.origin
        let dx = origin.x - start.x, dy = origin.y - start.y
        let distance = hypot(dx, dy)
        guard panel.isVisible, distance > 2, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            panel.setFrameOrigin(origin)
            CursorCompanion.lastPosition = p
            state.trail = []
            return
        }

        // Vary the bend and occasionally trace a small loop during a long move. The envelope
        // reaches zero at both ends, so every path lands exactly on the target before clicking.
        let bend = min(distance * CGFloat.random(in: 0.08...0.18), 42) * (Bool.random() ? 1 : -1)
        let normal = CGPoint(x: -dy / distance * bend, y: dx / distance * bend)
        let first = CGPoint(x: start.x + dx * 0.25 + normal.x,
                            y: start.y + dy * 0.25 + normal.y)
        let second = CGPoint(x: origin.x - dx * 0.18 - normal.x * 0.22,
                             y: origin.y - dy * 0.18 - normal.y * 0.22)
        let startTime = ProcessInfo.processInfo.systemUptime
        let duration = min(0.47, max(0.19, 0.18 + distance / 2600))
        let loopRadius: CGFloat = distance > 120 && Int.random(in: 0..<5) == 0 ? CGFloat.random(in: 5...12) : 0
        let loopDirection: CGFloat = Bool.random() ? 1 : -1
        var samples: [CGPoint] = [start]
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, self.motionTimer === timer else { timer.invalidate(); return }
                let elapsed = ProcessInfo.processInfo.systemUptime - startTime
                let t = CGFloat(min(1, elapsed / duration))
                let u = t * t * t * (t * (6 * t - 15) + 10)
                let v = 1 - u
                let envelope = sin(.pi * u) * loopRadius
                let phase = 2 * CGFloat.pi * u * loopDirection
                let x = v*v*v*start.x + 3*v*v*u*first.x + 3*v*u*u*second.x + u*u*u*origin.x + envelope * cos(phase)
                let y = v*v*v*start.y + 3*v*v*u*first.y + 3*v*u*u*second.y + u*u*u*origin.y + envelope * sin(phase)
                let position = CGPoint(x: x, y: y)
                self.panel.setFrameOrigin(position)
                CursorCompanion.lastPosition = CGPoint(x: x + Self.tipOffset.x,
                                                       y: y + Self.size.height - Self.tipOffset.y)
                if t < 1 {
                    samples.append(position)
                    if samples.count > 7 { samples.removeFirst() }
                } else if !samples.isEmpty {
                    samples.removeFirst()
                }
                self.state.trail = samples.dropLast().compactMap { sample in
                    let offset = CGPoint(x: sample.x - x, y: y - sample.y)
                    return (2...32).contains(hypot(offset.x, offset.y)) ? offset : nil
                }
                if t >= 1, self.moving {
                    self.moving = false
                    let action = self.clickArrival
                    self.clickArrival = nil
                    action?()
                }
                if t >= 1, samples.isEmpty {
                    timer.invalidate()
                    self.motionTimer = nil
                }
            }
        }
        moving = true
        motionTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func click(arrived: @escaping () -> Void) {
        let press = { [weak self] in
            guard let self else { return }
            self.releaseWork?.cancel()
            self.state.pressed = true
            CursorCompanion.playClick()
            let release = DispatchWorkItem { [weak self] in self?.state.pressed = false }
            self.releaseWork = release
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14, execute: release)
            arrived()
        }
        if moving { clickArrival = press }
        else { press() }
    }

    func dismiss(after seconds: Double) {
        hideWork?.cancel()
        cleanupWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.state.presence = .disappearing
            let finish = DispatchWorkItem { [weak self] in
                guard let self, self.state.presence == .disappearing else { return }
                self.motionTimer?.invalidate()
                self.motionTimer = nil
                self.panel.orderOut(nil)
                self.onDismiss()
            }
            self.cleanupWork = finish
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.disappearDuration + 0.04, execute: finish)
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}

private enum CursorPresence {
    case hidden
    case visible
    case disappearing
}

private final class AgentCursorState: ObservableObject {
    @Published var trail: [CGPoint] = []
    @Published var pressed = false
    @Published var agent: String
    /// Multi-colour fill (the rainbow tint); nil fills with `accent`.
    var fill: AnyShapeStyle?
    @Published var presence: CursorPresence = .hidden
    let accent: Color
    let phaseSeed: Double

    init(agent: String, accent: Color, phaseSeed: Double) {
        self.agent = agent
        self.accent = accent
        self.phaseSeed = phaseSeed
    }
}

private struct AgentCursorView: View {
    @ObservedObject var state: AgentCursorState
    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                for (index, point) in state.trail.enumerated() {
                    let factor = Double(index + 1) / Double(state.trail.count)
                    let radius = 2 + factor * 3
                    let x = AgentCursor.tipOffset.x + point.x
                    let y = AgentCursor.tipOffset.y + point.y
                    let dot = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                    context.fill(Path(ellipseIn: dot), with: .color(.white.opacity(factor * 0.32)))
                }
            }
            AgentCursorGlyph(agent: state.agent, accent: state.accent, pressed: state.pressed)
                .padding(AgentCursor.pad)
        }
        .frame(width: AgentCursor.size.width, height: AgentCursor.size.height, alignment: .topLeading)
        .opacity(presenceOpacity)
        .animation(presenceAnimation, value: state.presence)
    }

    private var presenceOpacity: Double {
        state.presence == .visible ? 1 : 0
    }

    private var presenceAnimation: Animation {
        switch state.presence {
        case .visible: .easeOut(duration: 0.14)
        case .disappearing: .easeInOut(duration: AgentCursor.disappearDuration)
        case .hidden: .linear(duration: 0.01)
        }
    }
}
