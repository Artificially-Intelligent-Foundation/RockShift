// Spoken feedback for command bar replies using macOS's built-in AVSpeechSynthesizer.
// Opt-in via Settings > Voice ("Speak replies aloud"). Strips lightweight markdown and caps
// very long replies so voice feedback stays concise; any new run, stop or voice input interrupts it.
import AVFoundation
import Foundation

@MainActor
final class SpeechOutput {
    static let shared = SpeechOutput()

    private let synthesizer = AVSpeechSynthesizer()
    private static let maxSpokenLength = 600

    func speak(_ raw: String, preferredLanguage: String) {
        let text = Self.cleanForSpeech(raw)
        guard !text.isEmpty else { return }
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }

        let utterance = AVSpeechUtterance(string: text)
        if let voice = Self.pickVoice(for: text, preferredLanguage: preferredLanguage) {
            utterance.voice = voice
        }
        synthesizer.speak(utterance)
    }

    func stop() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    static func cleanForSpeech(_ raw: String) -> String {
        var s = raw
        // Drop fenced code blocks and inline code ticks, markdown emphasis and links.
        s = s.replacingOccurrences(of: "```[\\s\\S]*?```", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\[([^\\]]+)\\]\\([^)]+\\)", with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: "[`*_#>]+", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.count > maxSpokenLength else { return s }
        let prefix = String(s.prefix(maxSpokenLength))
        if let end = prefix.lastIndex(where: { "。.!！？?\n".contains($0) }),
           prefix.distance(from: prefix.startIndex, to: end) > maxSpokenLength / 3 {
            return String(prefix[...end])
        }
        return prefix
    }

    private static func pickVoice(for text: String, preferredLanguage: String) -> AVSpeechSynthesisVoice? {
        if containsCJK(text) {
            let traditional = AppLanguage.running == "zh-Hant"
                || preferredLanguage.localizedCaseInsensitiveContains("hant")
                || preferredLanguage.localizedCaseInsensitiveContains("tw")
                || preferredLanguage.localizedCaseInsensitiveContains("hk")
            for code in (traditional ? ["zh-TW", "zh-HK", "zh-CN"] : ["zh-CN", "zh-TW"]) {
                if let v = AVSpeechSynthesisVoice(language: code) { return v }
            }
        }
        if !preferredLanguage.isEmpty, let v = AVSpeechSynthesisVoice(language: preferredLanguage) {
            return v
        }
        return AVSpeechSynthesisVoice(language: "en-US")
    }

    private static func containsCJK(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            (0x4E00...0x9FFF).contains(scalar.value) || (0x3400...0x4DBF).contains(scalar.value)
        }
    }
}
