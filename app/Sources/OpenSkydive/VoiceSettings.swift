// Settings > Voice: first the voice model cards (VoiceLocalSection: local, built-in and online, to
// download, use, set up or delete), then realtime audio, listen on open, the vocabulary and the rewrite.
import SwiftUI

struct VoiceSettingsSection: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var local = LocalVoiceModels.shared

    var body: some View {
        Group {
        // The models come first: picking one is what this page is for (the command bar's Voice capsule
        // picks among the same ones). Each card holds its own settings (Apple's language, Doubao's keys).
        VoiceLocalSection(settings: settings, local: local)
        Section("Realtime audio") {
            Toggle("Send my voice straight to the agent (Gemini Live)", isOn: Binding(
                get: { settings.speechEngine == LiveAudio.engine },
                set: { settings.speechEngine = $0 ? LiveAudio.engine : "apple" }))
            Text("Sends your voice to Google while listening. Uses your Gemini Live API key.")
                .font(.caption).foregroundStyle(.secondary)
        }
        Section("Voice") {
            Toggle("Start listening when the command bar opens", isOn: $settings.listenOnOpen)
            Toggle("Voice feedback", isOn: $settings.speakReplies)
            Text("Speak replies aloud. You can interrupt at any time.")
                .font(.caption).foregroundStyle(.secondary)
            VocabularyRow(settings: settings)
            Toggle("Rewrite what I say before sending", isOn: $settings.voiceRewrite)
            Text("Corrects speech recognition errors and adds punctuation.")
                .font(.caption).foregroundStyle(.secondary)
        }
        }
    }

}
