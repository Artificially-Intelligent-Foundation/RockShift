// Owns the command bar panel: a borderless, non-activating panel near the top of the screen that
// can take keyboard input without bringing OpenSkydive to the front.
import AppKit
import Carbon.HIToolbox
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
    var onNewTask: (() -> Void)?

    /// ⌘N starts a new task instead of continuing the last one.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if mods == .command, event.charactersIgnoringModifiers?.lowercased() == "n", let onNewTask {
            onNewTask()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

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
    private let flight = PanelFlight()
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
        let view = HUDView(model: model, supervisor: supervisor).modifier(FlightEffect(state: flight.state))
        let host = NSHostingView(rootView: view)
        panel.contentView = host
        panel.onCancel = { [weak self] in self?.escape() }
        panel.onUserClick = { [weak self] in self?.model.focusRequest += 1 }
        panel.onNewTask = { [weak self] in self?.model.newTask() }
        // Clicking elsewhere closes an idle bar, so it never keeps taking keys in the background.
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.model.isBusy, self.model.text.isEmpty else { return }
                self.hide()
            }
        }

        model.onStep = { [weak self] id, agent, point, label in
            self?.companion.follow(id: id, agent: agent, point: point, label: label)
        }
        model.onRunStarted = { [weak self] in
            guard let self, !self.settings.keepFocusInHUD else { return }
            self.panel.orderOut(nil)
            DockTile.show(open: false)
        }
        model.onRunEnded = { [weak self] id in
            if let id { self?.companion.dismiss(id: id, after: 1.8) }
        }
        installFnTap()
    }

    var isVisible: Bool { panel.isVisible }

    func toggle() { isVisible ? hide() : show() }

    /// `takeKey` is true when the user summoned the bar: it then receives typing while another app
    /// stays frontmost. Scripted opens pass false so they never capture the user's keystrokes.
    /// The pointer's context is noted before the bar appears, so "this" means what the user was
    /// pointing at, not the bar. `anchor` (a Dock click) makes the bar fly up out of that point.
    func show(takeKey: Bool = true, from anchor: NSPoint? = nil) {
        model.capturePointer()
        position()
        let target = anchor.map { flight.prepare(panel, from: $0) }
        if anchor == nil { flight.anchor = nil }
        panel.allowsKey = takeKey
        if !takeKey, panel.isKeyWindow { panel.resignKey() }
        panel.orderFrontRegardless()
        if takeKey { panel.makeKey(); model.focusRequest += 1 }
        if let target { flight.launch(panel, to: target) }
        DockTile.show(open: true)
        // Listening also opens during a run, so the user can steer it by voice; scripted opens never listen.
        if takeKey, settings.listenOnOpen, !model.isListening { model.toggleListening() }
    }

    /// Closes the bar; one opened from the Dock flies back into the Dock tile.
    func hide() {
        flight.land(panel) { [panel] in
            panel.orderOut(nil)
            DockTile.show(open: false)
        }
    }

    /// A Dock click toggles the bar with the anchor animation. The click can close an idle bar on its own
    /// (it takes the keyboard away), so a click just after a close is not read as a request to reopen.
    func dockClicked(at point: NSPoint) {
        if isVisible {
            if !flight.isLanding { hide() }
        } else if Date().timeIntervalSince(flight.landedAt) > 0.3 {
            show(from: point)
        }
    }

    /// A tap of Fn (pressed and released alone, within 0.6 s) while the bar has the keyboard starts
    /// voice input, and a second tap ends it. Fn held with another key (Fn+arrows, Fn+F-keys) is ignored.
    private func installFnTap() {
        var downAt: Date?
        NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { [weak self] event in
            guard let self, self.panel.isVisible, self.panel.isKeyWindow else { downAt = nil; return event }
            if event.type == .keyDown { downAt = nil; return event }
            guard event.keyCode == UInt16(kVK_Function) else { downAt = nil; return event }
            let others = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if event.modifierFlags.contains(.function) {
                downAt = others.isEmpty ? Date() : nil
            } else if let start = downAt, Date().timeIntervalSince(start) < 0.6 {
                downAt = nil
                self.model.toggleListening()
            }
            return event
        }
    }

    /// Esc stops listening first, then the run; with nothing going on it closes the bar.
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
