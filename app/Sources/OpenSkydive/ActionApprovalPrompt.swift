import AppKit
import Carbon.HIToolbox

private final class ApprovalPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
enum ActionApprovalPrompt {
    static func show(action: String, app: String, target: String, summary: String) -> Bool {
        let point = CursorCompanion.lastPosition ?? NSEvent.mouseLocation
        let panel = ApprovalPanel(contentRect: NSRect(x: point.x + 20, y: point.y - 66, width: 300, height: 76),
                            styleMask: [.borderless], backing: .buffered, defer: false)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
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
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window === panel, !event.isARepeat,
                  event.cgEvent?.getIntegerValueField(.eventSourceUnixProcessID) == 0 else { return event }
            if event.keyCode == UInt16(kVK_Tab) { NSApp.stopModal(withCode: .alertFirstButtonReturn); return nil }
            if event.keyCode == UInt16(kVK_Escape) { NSApp.stopModal(withCode: .alertSecondButtonReturn); return nil }
            return event
        }
        defer { if let monitor { NSEvent.removeMonitor(monitor) }; panel.orderOut(nil) }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        return NSApp.runModal(for: panel) == .alertFirstButtonReturn
    }
}
