// While the bar's run goes on and the bar is put away, all that stays at the top of the screen is our mark
// and a small capsule under it: what the run is thinking or doing, and a stop control. The result then
// appears where the run acted (OutputFloat). A click on the mark brings the whole bar back, to steer the run.
import AppKit
import Combine
import SwiftUI

/// Clicks reach the buttons at once, with the panel never taking key: typing stays with the frontmost app.
private final class BadgeHost<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class BadgePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class RunBadge {
    private let model: HUDModel
    private let settings: AppSettings
    private let panel: BadgePanel
    private let barVisible: () -> Bool
    private var subs = Set<AnyCancellable>()
    /// Mark, gap and capsule, with a margin around them for the glass edge.
    static let size = NSSize(width: 340, height: 96)

    init(model: HUDModel, settings: AppSettings, openBar: @escaping () -> Void, barVisible: @escaping () -> Bool) {
        self.model = model
        self.settings = settings
        self.barVisible = barVisible
        panel = BadgePanel(contentRect: NSRect(origin: .zero, size: Self.size),
                           styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        let view = ScaledContent(settings: settings) { RunBadgeView(model: model, openBar: openBar) }
        panel.contentView = BadgeHost(rootView: LocalizedRoot { view })
        // @Published sinks run before the property changes, so they pass the new value on.
        model.$phase.map { $0 == .running }.removeDuplicates().sink { [weak self] running in
            MainActor.assumeIsolated { self?.sync(running: running) }
        }.store(in: &subs)
    }

    /// Shows the badge while the bar's run goes on and the bar is away; call it whenever the bar shows or hides.
    func sync(running: Bool? = nil) {
        guard running ?? (model.phase == .running), !barVisible() else { panel.orderOut(nil); return }
        if !panel.isVisible { place() }
        panel.orderFrontRegardless()
    }

    /// Top centre of where the bar opens (HUDPlacement), its top edge on the bar's.
    private func place() {
        let s = CGFloat(settings.hudScale)
        let bar = HUDPlacement.frame(for: NSSize(width: HUDController.size.width * s, height: HUDController.size.height * s))
        let size = NSSize(width: (Self.size.width * s).rounded(), height: (Self.size.height * s).rounded())
        panel.setFrame(NSRect(x: bar.midX - size.width / 2, y: bar.maxY - size.height, width: size.width, height: size.height), display: true)
    }
}

private struct RunBadgeView: View {
    @ObservedObject var model: HUDModel
    var openBar: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Button(action: openBar) {
                Image(nsImage: BrandMark.companionImage(diameter: 96)).resizable().frame(width: 34, height: 34)
                    .background(Circle().fill(Color.black.opacity(0.01)))
            }
            .buttonStyle(.plain)
            .help("Open the command bar")
            HStack(spacing: 6) {
                Text(model.activity).font(.system(size: 11, weight: .semibold))
                    .lineLimit(1).truncationMode(.tail)
                    .shimmer(true)
                Button(action: model.stop) {
                    ZStack {
                        Circle().fill(.white)
                        RoundedRectangle(cornerRadius: 1.5).fill(Color.black.opacity(0.85)).frame(width: 6, height: 6)
                    }
                    .frame(width: 16, height: 16)
                }
                .buttonStyle(.plain)
                .help("Stop")
            }
            .padding(.leading, 10).padding(.trailing, 4)
            .frame(height: 24)
            .frame(maxWidth: 300)
            // The compositor draws the glass; this fill keeps the capsule clickable.
            .background(Capsule().fill(Color.black.opacity(0.01)))
            .darkGlass(in: Capsule())
            .environment(\.colorScheme, .dark)
        }
        .padding(.top, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
