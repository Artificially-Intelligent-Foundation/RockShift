// Voice input for the command bar. Voice mode (the mic button, a voice-key tap, listen-on-open) stays
// on until the user stops it: each take ends after a pause, the next one starts at once, and the take
// is sent only if the service says it is meant for the agent (POST /agent/intent), so talk with
// other people and filler words are left out. A voice-key hold is push-to-talk: one take, sent as is.
// Listening runs beside the run phase: a running task keeps receiving events while the user speaks,
// and a take is sent like typed text (a steer while a run is going, a follow-up after it ends).
import Foundation
import CoreGraphics

/// Voice-mode state the model keeps beside its published fields.
@MainActor
final class VoiceSession {
    let speech = SpeechInput()
    /// Voice mode: a new take follows each one until the user stops.
    var continuous = false
    /// Takes are checked with the service before they are sent (voice mode, not push-to-talk).
    var checksIntent = false
    var takeStarted = Date()
    /// Takes in a row that ended empty within a moment of starting: a recognizer that cannot run.
    var quickEmptyTakes = 0
    /// The last take being checked; the next one waits for it, so takes are sent in the order spoken.
    var delivery: Task<Void, Never>?
}

extension HUDModel {
    /// The mic button, a voice-key tap and listen-on-open: starts voice mode, or ends it and sends what was heard.
    func toggleListening() {
        isListening ? endVoice(send: true) : startVoice(continuous: true)
    }

    /// `continuous` false is push-to-talk (a voice-key hold): one take, sent without the intent check.
    func startVoice(continuous: Bool) {
        guard !isListening else { return }
        if settings.speechEngine == "doubao", DoubaoASR.credentials(appID: settings.doubaoAppID) == nil {
            voiceFailed("Doubao voice needs an App ID and Access Token in Settings")
            return
        }
        voice.continuous = continuous
        voice.checksIntent = continuous
        voice.quickEmptyTakes = 0
        isListening = true
        listeningLanguage = languageLine
        listen()
    }

    /// Ends voice mode. `send` delivers the take in progress (stop button, voice key); Esc discards it.
    func endVoice(send: Bool) {
        voice.continuous = false
        guard isListening else { return }
        // A take that has heard nothing yet is dropped: finishing it only earns a "no audio" error.
        if send, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { voice.speech.finishNow(); return }
        voice.speech.stop()
        isListening = false
    }

    private var languageLine: String {
        if settings.speechEngine == "doubao" { return "Listening · Doubao (Volcengine)" }
        let locale = SpeechLanguage.locale(for: settings.speechLanguage)
        return locale.map { "Listening in \(SpeechLanguage.displayName($0))" } ?? ""
    }

    private func listen() {
        capturePointer()
        text = ""
        voice.takeStarted = Date()
        let doubao = settings.speechEngine == "doubao" ? DoubaoASR.credentials(appID: settings.doubaoAppID) : nil
        let hotwords = doubao != nil ? DoubaoHotwords.collect(extra: settings.doubaoHotwords) : []
        voice.speech.start(
            locale: SpeechLanguage.locale(for: settings.speechLanguage),
            doubao: doubao,
            hotwords: hotwords,
            continuous: voice.continuous,
            onPartial: { [weak self] in self?.text = $0 },
            onUtterance: { [weak self] in self?.utteranceHeard($0) },
            onLevel: { [weak self] in self?.push(level: $0) },
            onEnd: { [weak self] final, error in self?.takeEnded(final, error: error) })
    }

    /// Server-VAD finalized utterance in continuous Doubao mode: deliver while the mic stays live.
    private func utteranceHeard(_ raw: String) {
        let heard = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !heard.isEmpty else { return }
        capturePointer()
        voice.quickEmptyTakes = 0
        deliver(heard)
    }

    private func takeEnded(_ final: String?, error: String?) {
        let heard = (final ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let age = Date().timeIntervalSince(voice.takeStarted)
        voice.quickEmptyTakes = heard.isEmpty && age < 1.5 ? voice.quickEmptyTakes + 1 : 0
        if !heard.isEmpty { deliver(heard) }
        // A dropped connection after a while is retried; one that fails at once ends voice mode.
        let recoverable = error == nil ? voice.quickEmptyTakes < 3 : age > 5
        if voice.continuous, recoverable {
            listen()
            return
        }
        isListening = false
        voice.continuous = false
        text = ""
        if let error { voiceFailed(error) } else if voice.quickEmptyTakes >= 3 { voiceFailed("Voice input keeps stopping") }
    }

    /// Push-to-talk sends at once; in voice mode the service first says whether the take is meant for the agent.
    private func deliver(_ heard: String) {
        guard voice.checksIntent else { submit(heard); return }
        listeningLanguage = "Checking: \(heard)"
        let previous = voice.delivery
        voice.delivery = Task {
            await previous?.value
            var verdict = await client.intent(heard)
            // The service restarts with the app: wait for it rather than send a take nobody checked.
            var waited = 0
            while verdict == nil, waited < 20 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                waited += 1
                verdict = await client.intent(heard)
            }
            if verdict?.instruction == false {
                listeningLanguage = "Not for me: \(heard)"
                NSLog("OpenSkydive: voice take left out (\(verdict?.reason ?? ""))")
                return
            }
            listeningLanguage = "Sent: \(heard)"
            submit(heard)
        }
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
