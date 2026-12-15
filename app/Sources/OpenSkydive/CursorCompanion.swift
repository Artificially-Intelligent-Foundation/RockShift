// The cursor companion: a click-through split-ring mark with a rounded pointer inside that glides to the
// target of each agent step, with a caption saying what the step does. The real pointer never moves.
import AppKit
import SwiftUI

@MainActor
final class CursorCompanion {
    private let panel: NSPanel
    private let state = CompanionState()
    private var hideWork: DispatchWorkItem?
    static let size = NSSize(width: 260, height: 120)

    init() {
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: CompanionView(state: state))
    }

    /// `point` is in screen points with a top-left origin on the main display (the service's frame).
    func follow(point: CGPoint?, label: String) {
        hideWork?.cancel()
        state.label = label
        if let point {
            let flippedY = (NSScreen.screens.first?.frame.height ?? 0) - point.y
            move(to: NSPoint(x: point.x, y: flippedY))
        } else if !panel.isVisible {
            let m = NSEvent.mouseLocation
            move(to: NSPoint(x: m.x + 40, y: m.y - 40))
        }
        panel.orderFrontRegardless()
    }

    /// Places the ring's pointer tip on `p` (AppKit coordinates).
    private func move(to p: NSPoint) {
        let origin = NSPoint(x: p.x - 40, y: p.y - Self.size.height + 40)
        let frame = NSRect(origin: origin, size: Self.size)
        if panel.isVisible {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.35
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
    }

    func dismiss(after seconds: Double) {
        let work = DispatchWorkItem { [weak self] in self?.panel.orderOut(nil) }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    /// For scripted screenshots: show it beside the command bar.
    func preview() {
        guard let screen = NSScreen.main else { return }
        state.label = "Clicking “=” in Calculator"
        move(to: NSPoint(x: screen.visibleFrame.midX + 60, y: screen.visibleFrame.maxY - 200))
        panel.orderFrontRegardless()
    }
}

final class CompanionState: ObservableObject {
    @Published var label = ""
}

struct CompanionView: View {
    @ObservedObject var state: CompanionState
    @State private var breathe = false

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(nsImage: BrandMark.companionImage(diameter: 72))
                .resizable()
                .frame(width: 72, height: 72)
                .scaleEffect(breathe ? 1.05 : 0.95)
                .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
                .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: breathe)
            if !state.label.isEmpty {
                Text(state.label)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(2)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .glass(in: Capsule())
                    .padding(.top, 52)
            }
        }
        .frame(width: CursorCompanion.size.width, height: CursorCompanion.size.height, alignment: .topLeading)
        .padding(.leading, 4)
        .onAppear { breathe = true }
    }
}
