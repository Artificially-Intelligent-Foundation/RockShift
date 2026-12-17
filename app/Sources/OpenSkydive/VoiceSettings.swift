// Settings > Voice: first the voice models (VoiceLocalSection: local, built-in and remote, to download,
// use or delete), Doubao's App ID and Access Token (saved to the Keychain) while Doubao is chosen, then
// listen on open, Apple's recognition language, the vocabulary and the rewrite.
import SwiftUI

struct VoiceSettingsSection: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var local = LocalVoiceModels.shared
    @State private var token = ""
    @State private var tokenSaved = false

    var body: some View {
        Group {
        // The models come first: picking one is what this page is for (the command bar's Voice capsule
        // picks among the same ones). Doubao's credentials follow the list while Doubao is chosen.
        VoiceLocalSection(settings: settings, local: local, doubaoReady: tokenSaved)
        if settings.speechEngine == "doubao" {
            Section("Doubao streaming ASR 2.0") {
                TextField("App ID", text: $settings.doubaoAppID)
                HStack {
                    SecureField("Access Token", text: $token)
                    Button("Save") {
                        DoubaoASR.saveToken(token.trimmingCharacters(in: .whitespacesAndNewlines), appID: settings.doubaoAppID)
                        token = ""
                        refresh()
                    }
                    .disabled(token.isEmpty || settings.doubaoAppID.isEmpty)
                }
                Text(tokenSaved ? "Access Token saved in the Keychain. Speech uses Doubao streaming ASR 2.0 with dual-pass correction and semantic smoothing."
                     : "From the Volcengine speech console: an app with Doubao streaming ASR 2.0 enabled. Speech is sent to Volcengine.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        Section("Voice") {
            Toggle("Start listening when the command bar opens", isOn: $settings.listenOnOpen)
            if settings.speechEngine == "apple" {
                Picker("Language", selection: $settings.speechLanguage) {
                    Text("Automatic (follow the input source)").tag(SpeechLanguage.automatic)
                    Divider()
                    ForEach(SpeechLanguage.choices, id: \.id) { Text($0.name).tag($0.id) }
                }
                Text("Speech is recognised on this Mac as you talk, in one language per take. Automatic uses the keyboard input source that is active when listening starts: Pinyin listens in Chinese, ABC in English.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            VocabularyRow(settings: settings)
            Toggle("Rewrite what I say before sending", isOn: $settings.voiceRewrite)
            Text("The agent's model fixes misheard words against the vocabulary, adds punctuation and drops filler words, in the same call that checks a take is meant for the agent.")
                .font(.caption).foregroundStyle(.secondary)
        }
        }
        .onAppear(perform: refresh)
        .onChange(of: settings.doubaoAppID) { refresh() }
    }

    private func refresh() {
        tokenSaved = DoubaoASR.readToken(appID: settings.doubaoAppID) != nil
    }
}
