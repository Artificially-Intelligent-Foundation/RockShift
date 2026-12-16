// Liquid Glass for the Settings window: the window itself becomes an NSGlassEffectView (macOS 26 and later),
// and a tab bar in the toolbar, whose selection slides between tabs, replaces the TabView bezel.
import AppKit
import SwiftUI

/// Put in a window's SwiftUI content: moves the window's content view into an NSGlassEffectView and clears
/// the window background, so the whole window is Liquid Glass. Before macOS 26 it does nothing.
struct WindowGlass: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Installer() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class Installer: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            // The tab bar sits in the toolbar where the title would be.
            window.titleVisibility = .hidden
            guard #available(macOS 26.0, *) else { return }
            // Re-parenting the content view moves this view again; the next pass sees the glass and stops.
            DispatchQueue.main.async { Self.install(in: window) }
        }

        @available(macOS 26.0, *)
        private static func install(in window: NSWindow) {
            guard let content = window.contentView, !(content is NSGlassEffectView) else { return }
            let glass = NSGlassEffectView(frame: content.frame)
            glass.style = .regular
            glass.cornerRadius = 0
            glass.autoresizingMask = [.width, .height]
            window.contentView = glass
            glass.contentView = content
            window.isOpaque = false
            window.backgroundColor = .clear
        }
    }
}

struct SettingsTab: Identifiable, Equatable {
    let id: String
    let title: String
    let symbol: String
}

/// The Settings tab bar in the window toolbar: a Liquid Glass capsule with one button per tab, the selected tab on a lighter capsule that springs over.
struct GlassTabBar: View {
    let tabs: [SettingsTab]
    @Binding var selection: String
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 2) {
            ForEach(tabs) { t in
                Button {
                    withAnimation(.spring(duration: 0.35, bounce: 0.2)) { selection = t.id }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: t.symbol).font(.system(size: 12, weight: .semibold))
                        Text(t.title).font(.system(size: 13, weight: .semibold)).fixedSize()
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .foregroundStyle(selection == t.id ? Color.primary : Color.secondary)
                    .background {
                        if selection == t.id {
                            Capsule().fill(Color.primary.opacity(0.1)).matchedGeometryEffect(id: "pill", in: pill)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .fixedSize()
        .glass(in: Capsule())
    }
}
