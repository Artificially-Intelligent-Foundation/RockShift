// Voice input for the command bar. Listening runs beside the run phase: a running task keeps
// receiving events while the user speaks, and the final transcript is sent like typed text
// (a steer while a run is going, a follow-up after it ends).
import Foundation
import CoreGraphics

extension HUDModel {
    func toggleListening() {
        if isListening { speech.finishNow(); return }
        capturePointer()
        let locale = SpeechLanguage.locale(for: settings.speechLanguage)
        let doubao = settings.speechEngine == "doubao" ? DoubaoASR.credentials(appID: settings.doubaoAppID) : nil
        if settings.speechEngine == "doubao", doubao == nil {
            voiceFailed("Doubao voice needs an App ID and Access Token in Settings")
            return
        }
        isListening = true
        listeningLanguage = doubao != nil ? "Listening · Doubao (Volcengine)"
            : locale.map { "Listening in \(SpeechLanguage.displayName($0))" } ?? ""
        speech.start(
            locale: locale,
            doubao: doubao,
            onPartial: { [weak self] in self?.text = $0 },
            onLevel: { [weak self] in self?.push(level: $0) },
            onEnd: { [weak self] final, error in
                guard let self else { return }
                self.isListening = false
                if let error { self.voiceFailed(error); return }
                if let final, !final.isEmpty { self.text = final; self.submit() }
            })
    }

    /// A voice error never ends a running task: it only shows in the activity line.
    private func voiceFailed(_ message: String) {
        if phase != .running { phase = .failed(message) }
        activity = message
    }

    private func push(level: CGFloat) {
        levels = Array(levels.dropFirst()) + [max(0.12, min(1, level))]
    }
}
