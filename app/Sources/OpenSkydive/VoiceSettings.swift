// Settings > General > Voice: listen on open, the engine (Apple on this Mac, or Doubao on Volcengine),
// Apple's recognition language, Doubao's App ID and Access Token (saved to the Keychain), and for both
// engines the vocabulary and the rewrite.
import SwiftUI

struct VoiceSettingsSection: View {
    @ObservedObject var settings: AppSettings
    @State private var token = ""
    @State private var tokenSaved = false

    var body: some View {
        Section("Voice") {
            Toggle("Start listening when the command bar opens", isOn: $settings.listenOnOpen)
            Picker("Engine", selection: $settings.speechEngine) {
                Text("Apple (on this Mac, streaming)").tag("apple")
                Text("Doubao (Volcengine, cloud)").tag("doubao")
            }
            if settings.speechEngine == "doubao" {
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
            } else {
                Picker("Language", selection: $settings.speechLanguage) {
                    Text("Automatic (follow the input source)").tag(SpeechLanguage.automatic)
                    Divider()
                    ForEach(SpeechLanguage.choices, id: \.id) { Text($0.name).tag($0.id) }
                }
                Text("Speech is recognised on this Mac as you talk, in one language per take. Automatic uses the keyboard input source that is active when listening starts: Pinyin listens in Chinese, ABC in English.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            TextField("Vocabulary", text: $settings.vocabulary, prompt: Text(verbatim: "OpenSkydive, Device Hub, divide help => Device Hub"), axis: .vertical)
                .lineLimit(1...4)
            Text("Names and terms to recognise, separated by commas or lines; running apps are added automatically. Write \"heard => meant\" to always replace a word the recogniser gets wrong.")
                .font(.caption).foregroundStyle(.secondary)
            Toggle("Rewrite what I say before sending", isOn: $settings.voiceRewrite)
            Text("The agent's model fixes misheard words against the vocabulary, adds punctuation and drops filler words, in the same call that checks a take is meant for the agent.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .onAppear(perform: refresh)
        .onChange(of: settings.doubaoAppID) { refresh() }
    }

    private func refresh() {
        tokenSaved = DoubaoASR.readToken(appID: settings.doubaoAppID) != nil
    }
}
