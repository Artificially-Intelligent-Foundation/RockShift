// Previews for scripted screenshots: listening and running states with no audio and no service call.
import Foundation

extension HUDModel {
    func previewListening() {
        isListening = true
        text = String(localized: "Open Calculator and add 12 and 44")
        levels = [0.35, 0.8, 0.55, 0.95, 0.45]
    }

    func previewRunning() {
        phase = .running
        activity = String(localized: "Clicking “+” in Calculator")
        onStep?("preview-claude", "Claude Code", nil, activity)
    }

    /// A failed run (or voice error) with its output card, as the user sees one.
    func previewFailed() {
        phase = .failed(String(localized: "Doubao voice needs an App ID and Access Token in Settings"))
        activity = String(localized: "Doubao voice needs an App ID and Access Token in Settings")
    }
}
