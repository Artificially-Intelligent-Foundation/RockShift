// The voice key: one modifier key pressed on its own, anywhere on the Mac. A tap opens the command
// bar and starts voice input, a second tap ends the take and sends it; held down, it talks until
// released. Watching keys outside the app uses the Accessibility grant OpenSkydive already has.
import AppKit
import Carbon.HIToolbox

enum VoiceKey: String, CaseIterable, Identifiable {
    case fn, rightOption, rightCommand, off

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fn: return "Fn (🌐)"
        case .rightOption: return "Right ⌥ Option"
        case .rightCommand: return "Right ⌘ Command"
        case .off: return "Off"
        }
    }

    /// Short form for menus and hints.
    var symbol: String {
        switch self {
        case .fn: return "Fn"
        case .rightOption: return "Right ⌥"
        case .rightCommand: return "Right ⌘"
        case .off: return ""
        }
    }

    fileprivate var keyCode: UInt16? {
        switch self {
        case .fn: return UInt16(kVK_Function)
        case .rightOption: return UInt16(kVK_RightOption)
        case .rightCommand: return UInt16(kVK_RightCommand)
        case .off: return nil
        }
    }

    fileprivate var flag: NSEvent.ModifierFlags {
        switch self {
        case .fn: return .function
        case .rightOption: return .option
        case .rightCommand: return .command
        case .off: return []
        }
    }
}

/// Tells taps from holds. The key must be pressed alone: any other key or modifier during the press
/// (Fn+arrows, Fn+F-keys, ⌥-typed characters, ⌘ shortcuts) cancels it, so ordinary use never talks.
@MainActor
final class VoiceKeyMonitor {
    var onTap: () -> Void = {}
    var onHoldStart: () -> Void = {}
    var onHoldEnd: () -> Void = {}

    /// A press longer than this is a hold.
    static let holdAfter: TimeInterval = 0.4
    private var key = VoiceKey.off
    private var monitors: [Any] = []
    private var down = false
    private var holding = false
    private var holdTimer: Timer?

    func watch(_ key: VoiceKey) {
        stop()
        self.key = key
        guard key != .off else { return }
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.handle(event)
            return event
        }) { monitors.append(local) }
    }

    func stop() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
        cancel()
    }

    private func handle(_ event: NSEvent) {
        if event.type == .keyDown {
            if !holding { cancel() }
            return
        }
        guard event.keyCode == key.keyCode else {
            if !holding { cancel() }
            return
        }
        let others = event.modifierFlags.intersection([.command, .option, .control, .shift, .function])
            .subtracting(key.flag)
        if event.modifierFlags.contains(key.flag) {
            guard others.isEmpty else { cancel(); return }
            down = true
            holdTimer = Timer.scheduledTimer(withTimeInterval: Self.holdAfter, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.down else { return }
                    self.holding = true
                    self.onHoldStart()
                }
            }
        } else if down {
            let wasHolding = holding
            cancel()
            wasHolding ? onHoldEnd() : onTap()
        }
    }

    private func cancel() {
        holdTimer?.invalidate()
        holdTimer = nil
        down = false
        holding = false
    }
}
