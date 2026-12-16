// A glass capsule that grows a dark Liquid Glass card out of itself and melts back into it: the command
// bar's replacement for SwiftUI `Menu`, whose NSMenu cannot draw Liquid Glass. Both shapes stay mounted in
// one GlassMorph, so the system draws the liquid neck between them; one `expansion` value, set inside one
// spring, drives the card's size, corner, offset and the rows' fade.
import AppKit
import SwiftUI

/// GlassEffectContainer on macOS 26 and later: glass shapes inside merge, and pull a neck as they part.
struct GlassMorph<Content: View>: View {
    var spacing: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        if #available(macOS 26.0, *) { GlassEffectContainer(spacing: spacing) { content } } else { content }
    }
}

extension View {
    /// Ties a glass shape to its partner in the same GlassMorph so the two morph into each other.
    @ViewBuilder func glassID(_ id: String, in ns: Namespace.ID) -> some View {
        if #available(macOS 26.0, *) { self.glassEffectID(id, in: ns) } else { self }
    }
}

struct GlassDropdown<Label: View, Rows: View>: View {
    @Binding var isOpen: Bool
    /// True before the card starts to open, false once it has melted back: the HUD panel makes room for it.
    var onRoomNeeded: (Bool) -> Void = { _ in }
    @ViewBuilder var label: Label
    /// The card's rows; call `dismiss` after a row acts.
    @ViewBuilder var rows: (_ dismiss: @escaping () -> Void) -> Rows

    @Namespace private var glass
    @State private var expansion: CGFloat = 0
    /// Measured at rest, never per frame: the trigger in window coordinates and the rows' natural size.
    @State private var trigger: CGRect = .zero
    @State private var card: CGSize = .zero
    @State private var monitors: [Any] = []
    private let gap = Pill.gap
    private let radius: CGFloat = 18

    var body: some View {
        GlassMorph(spacing: gap + 6) {
            Button { isOpen.toggle() } label: {
                label.font(Pill.font).padding(.horizontal, Pill.inset).frame(height: Pill.height).contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .darkGlass(in: Capsule())
            .glassID("trigger", in: glass)
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { trigger = g.frame(in: .global) }
                    .onChange(of: g.frame(in: .global)) { _, f in trigger = f }
            })
            .background(alignment: .topLeading) { grown }
        }
        // The container renders its glass with its own colour scheme, not each shape's: keep it dark here.
        .environment(\.colorScheme, .dark)
        .onChange(of: isOpen) { _, now in animate(now) }
        .onDisappear {
            removeMonitors()
            if isOpen || expansion > 0 { isOpen = false; expansion = 0; onRoomNeeded(false) }
        }
    }

    /// The card: laid out once at its natural size, framed and clipped to the moving size, glass last.
    private var grown: some View {
        let shape = RoundedRectangle(cornerRadius: mix(trigger.height / 2, radius), style: .continuous)
        return rows { isOpen = false }
            .fixedSize()
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { card = g.size }
                    .onChange(of: g.size) { _, s in card = s }
            })
            .opacity(max(0, expansion * 1.7 - 0.7))
            .frame(width: mix(trigger.width, card.width), height: mix(trigger.height, card.height), alignment: .topLeading)
            // Glass pixels are drawn by the compositor and pass clicks through; this near-clear fill keeps them.
            .background(Color.black.opacity(0.01))
            .clipShape(shape)
            .darkGlass(in: shape)
            .glassID("card", in: glass)
            .offset(y: (trigger.height + gap) * expansion)
            .allowsHitTesting(isOpen)
            .accessibilityHidden(!isOpen)
    }

    private func mix(_ closed: CGFloat, _ open: CGFloat) -> CGFloat { closed + (open - closed) * expansion }

    private func animate(_ open: Bool) {
        if open { onRoomNeeded(true); addMonitors() } else { removeMonitors() }
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let spring: Animation = reduce ? .easeInOut(duration: 0.12)
            : open ? .spring(duration: 0.42, bounce: 0.22) : .spring(duration: 0.3, bounce: 0)
        withAnimation(spring, completionCriteria: .logicallyComplete) {
            expansion = open ? 1 : 0
        } completion: {
            if !isOpen { onRoomNeeded(false) }
        }
    }

    /// Esc closes the card (and is not passed on, so the bar stays); a click anywhere else closes it.
    private func addMonitors() {
        removeMonitors()
        let local = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { e in
            if e.type == .keyDown {
                guard e.keyCode == 53 else { return e }
                isOpen = false
                return nil
            }
            if !inside(e) { isOpen = false }
            return e
        }
        let global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { _ in isOpen = false }
        monitors = [local, global].compactMap { $0 }
    }

    private func removeMonitors() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }

    private func inside(_ e: NSEvent) -> Bool {
        guard let content = e.window?.contentView else { return false }
        let p = CGPoint(x: e.locationInWindow.x, y: content.bounds.height - e.locationInWindow.y)
        let open = CGRect(x: trigger.minX, y: trigger.maxY + gap, width: card.width, height: card.height)
        return trigger.contains(p) || open.contains(p)
    }
}
