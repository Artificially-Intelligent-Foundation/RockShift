import AppKit
import Carbon.HIToolbox

private final class ApprovalPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// The Tab/Esc review prompt. It never runs a modal loop: the main actor stays free so the app and
/// the user's cursor keep responding while an approval waits.
@MainActor
final class ActionApprovalPromptController {
    private let panel: ApprovalPanel
    private var monitor: Any?
    private var timeout: DispatchWorkItem?
    private var resolve: ((Bool) -> Void)?
    private var cancelled = false

    init(action: String, app: String, target: String, summary: String) {
        let point = CursorCompanion.lastPosition ?? NSEvent.mouseLocation
        panel = ApprovalPanel(contentRect: NSRect(x: point.x + 20, y: point.y - 66, width: 300, height: 76),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        let cleanTarget = target.replacingOccurrences(of: #"^\s*\d+\s+(button|link|menu item|checkbox)\s*"#, with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = action == "click" && !cleanTarget.isEmpty ? cleanTarget : [String(ui: "Review action"), app].filter { !$0.isEmpty }.joined(separator: " · ")
        let label = NSTextField(wrappingLabelWithString: summary.isEmpty ? fallback : summary)
        label.textColor = .white
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.maximumNumberOfLines = 2
        label.lineBreakMode = .byTruncatingTail
        label.frame = NSRect(x: 10, y: 30, width: 280, height: 38)
        let hint = NSTextField(labelWithString: String(ui: "Tab to allow · Esc to deny"))
        hint.textColor = .secondaryLabelColor
        hint.font = .systemFont(ofSize: 11)
        hint.frame = NSRect(x: 10, y: 9, width: 280, height: 16)
        let background = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 300, height: 76))
        background.material = .hudWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 10
        background.addSubview(label)
        background.addSubview(hint)
        panel.contentView = background
    }

    func begin(_ continuation: CheckedContinuation<Bool, Never>) {
        guard !cancelled else { continuation.resume(returning: false); return }
        resolve = { continuation.resume(returning: $0) }
        ActionApprovalPrompt.active[ObjectIdentifier(self)] = self
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.panel, !event.isARepeat,
                  event.cgEvent?.getIntegerValueField(.eventSourceUnixProcessID) == 0 else { return event }
            if event.keyCode == UInt16(kVK_Tab) { self.finish(true); return nil }
            if event.keyCode == UInt16(kVK_Escape) { self.finish(false); return nil }
            return event
        }
        let work = DispatchWorkItem { [weak self] in self?.finish(false) }
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 120, execute: work)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func cancel() {
        cancelled = true
        finish(false)
    }

    func finish(_ allow: Bool) {
        guard let resolve else { cancelled = true; return }
        self.resolve = nil
        if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        timeout?.cancel()
        timeout = nil
        panel.orderOut(nil)
        ActionApprovalPrompt.active.removeValue(forKey: ObjectIdentifier(self))
        resolve(allow)
    }
}

@MainActor
enum ActionApprovalPrompt {
    static var active: [ObjectIdentifier: ActionApprovalPromptController] = [:]

    static func show(action: String, app: String, target: String, summary: String) async -> Bool {
        let controller = ActionApprovalPromptController(action: action, app: app, target: target, summary: summary)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                controller.begin(continuation)
            }
        } onCancel: {
            Task { @MainActor in controller.cancel() }
        }
    }
}
