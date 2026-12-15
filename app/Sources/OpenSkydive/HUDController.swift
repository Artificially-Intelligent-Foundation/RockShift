// Owns the command bar panel: a borderless, non-activating panel near the top of the screen that
// can take keyboard input without bringing OpenSkydive to the front.
import AppKit
import SwiftUI

final class HUDPanel: NSPanel {
    var onCancel: (() -> Void)?
    /// False for scripted opens: ordering a non-activating panel front can make it key, and a key
    /// panel takes typing from the frontmost app.
    var allowsKey = true
    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
    var onUserClick: (() -> Void)?

    /// A click in the bar is the user asking to type, also when a scripted open left it unable to
    /// take key: without this the click lands but typing still goes to the frontmost app.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, !isKeyWindow {
            allowsKey = true
            makeKey()
            onUserClick?()
        }
        super.sendEvent(event)
    }
}

@MainActor
final class HUDController {
    let model: HUDModel
    let companion = CursorCompanion()
    private let settings: AppSettings
    private let panel: HUDPanel
    static let size = NSSize(width: 600, height: 130)

    init(settings: AppSettings, supervisor: ServiceSupervisor) {
        self.settings = settings
        model = HUDModel(supervisor: supervisor, settings: settings)
        panel = HUDPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                         styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                         backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        let host = NSHostingView(rootView: HUDView(model: model, supervisor: supervisor))
        panel.contentView = host
        panel.onCancel = { [weak self] in self?.escape() }
        panel.onUserClick = { [weak self] in self?.model.focusRequest += 1 }
        // Clicking elsewhere closes an idle bar, so it never keeps taking keys in the background.
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.model.isBusy, self.model.text.isEmpty else { return }
                self.hide()
            }
        }

        model.onStep = { [weak self] point, label in self?.companion.follow(point: point, label: label) }
        model.onRunStarted = { [weak self] in
            guard let self, !self.settings.keepFocusInHUD else { return }
            self.panel.orderOut(nil)
        }
        model.onRunEnded = { [weak self] in self?.companion.dismiss(after: 1.5) }
    }

    var isVisible: Bool { panel.isVisible }

    func toggle() { isVisible ? hide() : show() }

    /// `takeKey` is true when the user summoned the bar: it then receives typing while another app
    /// stays frontmost. Scripted opens pass false so they never capture the user's keystrokes.
    func show(takeKey: Bool = true) {
        position()
        panel.allowsKey = takeKey
        if !takeKey, panel.isKeyWindow { panel.resignKey() }
        panel.orderFrontRegardless()
        if takeKey { panel.makeKey(); model.focusRequest += 1 }
        if settings.listenOnOpen, !model.isBusy { model.toggleListening() }
    }

    func hide() {
        panel.orderOut(nil)
    }

    /// Esc stops what is going on; with nothing going on it closes the bar.
    private func escape() {
        if model.isBusy { model.stop() } else { hide() }
    }

    /// Top centre of the screen under the pointer, just below the menu bar.
    private func position() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main ?? NSScreen.screens[0]
        let size = Self.size
        let vf = screen.visibleFrame
        panel.setFrame(NSRect(x: vf.midX - size.width / 2, y: vf.maxY - size.height - 24,
                              width: size.width, height: size.height), display: true)
    }
}
