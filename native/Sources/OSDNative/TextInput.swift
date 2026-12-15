import ApplicationServices
import Carbon
import CoreGraphics
import Foundation

/// Types Unicode text (including Chinese and emoji) into a background app without stealing focus.
/// `\n` and `\t` are dispatched as Return / Tab key events; printable runs prefer AX selected-text
/// insertion when the target element supports it, falling back to CGEvent Unicode key events to pid.
enum TextInput {
    static func type(pid: pid_t, text: String) throws {
        guard AXIsProcessTrusted() else {
            throw NativeError.permission("accessibility")
        }
        guard !text.isEmpty else { return }
        AXHelpers.enableManualAccessibilityIfNeeded(pid: pid)

        let isElectron = AppResolver.isElectron(pid: pid)
        let editable = findEditableElement(pid: pid)

        // Multi-line AXTextArea accepts full Unicode + newlines + tabs atomically via AXSelectedText
        // even when the app is in the background (where CGEvent Return/Tab may be ignored).
        if let el = editable, AXHelpers.str(el, kAXRoleAttribute) == "AXTextArea" {
            if isElectron {
                let before = AXHelpers.str(el, kAXValueAttribute)
                if insertAndVerify(el, text: text, before: before) { return }
            } else if setSelectedText(el, text: text) {
                return
            }
        }

        let beforeVal = editable.map { AXHelpers.str($0, kAXValueAttribute) }
        var run = ""
        for ch in text {
            if ch == "\n" || ch == "\r" {
                if !run.isEmpty { try sendRun(pid: pid, text: run, editable: editable, isElectron: isElectron); run = "" }
                try KeyInput.postKey(pid: pid, keyCode: CGKeyCode(kVK_Return))
            } else if ch == "\t" {
                if !run.isEmpty { try sendRun(pid: pid, text: run, editable: editable, isElectron: isElectron); run = "" }
                try KeyInput.postKey(pid: pid, keyCode: CGKeyCode(kVK_Tab))
            } else {
                run.append(ch)
            }
        }
        if !run.isEmpty {
            try sendRun(pid: pid, text: run, editable: editable, isElectron: isElectron)
        }

        // Verify readback on Electron apps or when an editable AX control was targeted.
        if isElectron {
            usleep(60_000)
            guard let el = editable ?? findEditableElement(pid: pid) else {
                throw NativeError.needsFocus("no accessible editable element in background Electron app")
            }
            let afterVal = AXHelpers.str(el, kAXValueAttribute)
            if afterVal == (beforeVal ?? "") {
                throw NativeError.needsFocus("text did not land in background Electron element")
            }
        }
    }

    private static func insertAndVerify(_ el: AXUIElement, text: String, before: String) -> Bool {
        if setSelectedText(el, text: text) {
            usleep(30_000)
            if AXHelpers.str(el, kAXValueAttribute) != before { return true }
        }
        // Fallback for Chromium/Monaco AXTextArea that rejects AXSelectedText but accepts AXValue.
        var valSettable = DarwinBoolean(false)
        if AXUIElementIsAttributeSettable(el, kAXValueAttribute as CFString, &valSettable) == .success,
           valSettable.boolValue {
            let next = before + text
            if AXUIElementSetAttributeValue(el, kAXValueAttribute as CFString, next as CFTypeRef) == .success {
                usleep(30_000)
                if AXHelpers.str(el, kAXValueAttribute) != before { return true }
            }
        }
        return false
    }

    private static func sendRun(pid: pid_t, text: String, editable: AXUIElement?, isElectron: Bool) throws {
        if let el = editable ?? findEditableElement(pid: pid) {
            if isElectron {
                let before = AXHelpers.str(el, kAXValueAttribute)
                if insertAndVerify(el, text: text, before: before) { return }
            } else if setSelectedText(el, text: text) {
                return
            }
        }
        try postUnicodeEvents(pid: pid, text: text)
    }

    /// Insert text at the current selection of an editable text control.
    private static func setSelectedText(_ el: AXUIElement, text: String) -> Bool {
        var settable = DarwinBoolean(false)
        if AXUIElementIsAttributeSettable(el, kAXSelectedTextAttribute as CFString, &settable) == .success,
           settable.boolValue {
            return AXUIElementSetAttributeValue(el, kAXSelectedTextAttribute as CFString, text as CFTypeRef) == .success
        }
        return false
    }

    private static func findEditableElement(pid: pid_t) -> AXUIElement? {
        let appEl = AXUIElementCreateApplication(pid)
        if let focused = AXHelpers.attr(appEl, kAXFocusedUIElementAttribute) {
            let el = focused as! AXUIElement
            if isEditableText(el) { return el }
        }
        guard let win = AXHelpers.mainWindowElement(pid: pid) else { return nil }
        if let focused = AXHelpers.attr(win, kAXFocusedUIElementAttribute) {
            let el = focused as! AXUIElement
            if isEditableText(el) { return el }
        }
        // BFS for the first editable AXTextArea or AXTextField in the main window.
        var queue: [(AXUIElement, Int)] = [(win, 0)]
        var visited = 0
        while !queue.isEmpty && visited < 800 {
            let (el, d) = queue.removeFirst()
            visited += 1
            if isEditableText(el) { return el }
            if d < 24 {
                for c in AXHelpers.children(el) { queue.append((c, d + 1)) }
            }
        }
        return nil
    }

    private static func isEditableText(_ el: AXUIElement) -> Bool {
        let role = AXHelpers.str(el, kAXRoleAttribute)
        guard role == "AXTextArea" || role == "AXTextField" || role == "AXComboBox" else { return false }
        var settable = DarwinBoolean(false)
        if AXUIElementIsAttributeSettable(el, kAXSelectedTextAttribute as CFString, &settable) == .success && settable.boolValue {
            return true
        }
        if AXUIElementIsAttributeSettable(el, kAXValueAttribute as CFString, &settable) == .success && settable.boolValue {
            return true
        }
        return false
    }

    /// Post CGEvent keyboard events directly to `pid` carrying UTF-16 payloads.
    /// Single ASCII characters also carry their virtual keycode so keycode-sensitive apps (e.g. Calculator) accept them.
    private static func postUnicodeEvents(pid: pid_t, text: String) throws {
        for ch in text {
            let utf16 = Array(String(ch).utf16)
            if ch.isASCII, let (code, shift) = KeyInput.keyCode(for: String(ch)) {
                let flags: CGEventFlags = shift ? .maskShift : []
                try KeyInput.postKey(pid: pid, keyCode: code, flags: flags, unicode: utf16)
            } else {
                try KeyInput.postKey(pid: pid, keyCode: 0, flags: [], unicode: utf16)
            }
        }
    }
}
