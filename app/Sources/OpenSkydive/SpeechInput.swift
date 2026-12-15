// Voice input with the Speech framework. Recognition runs on this Mac whenever the recognizer
// supports it; audio is captured only while listening. A pause of 1.6 s after speech ends the take.
// The caller picks the locale (SpeechLanguage); one take recognises one language.
import AVFoundation
import Speech

@MainActor
final class SpeechInput {
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var latest = ""
    private var lastChange = Date()
    private var silenceTimer: Timer?
    private var onEnd: ((String?, String?) -> Void)?

    func start(locale: Locale?, onPartial: @escaping (String) -> Void, onLevel: @escaping (CGFloat) -> Void,
               onEnd: @escaping (String?, String?) -> Void) {
        self.onEnd = onEnd
        Task {
            guard await Self.authorized() else {
                end(error: "Allow Microphone and Speech Recognition in Settings to talk to OpenSkydive")
                return
            }
            let recognizer = locale.flatMap { SFSpeechRecognizer(locale: $0) }
            guard let recognizer, recognizer.isAvailable else { end(error: "Speech recognition is unavailable"); return }
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
            self.request = request
            latest = ""
            lastChange = Date()

            let input = engine.inputNode
            input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in
                request.append(buffer)
                let level = Self.rms(buffer)
                DispatchQueue.main.async { onLevel(level) }
            }
            do {
                engine.prepare()
                try engine.start()
            } catch {
                end(error: "Microphone could not start: \(error.localizedDescription)")
                return
            }
            task = recognizer.recognitionTask(with: request) { result, error in
                let text = result?.bestTranscription.formattedString
                let isFinal = result?.isFinal ?? false
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        if let text, text != self.latest { self.latest = text; self.lastChange = Date(); onPartial(text) }
                        if isFinal || (error != nil && !self.latest.isEmpty) { self.end(error: nil) }
                    }
                }
            }
            silenceTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in
                MainActor.assumeIsolated {
                    guard !self.latest.isEmpty, Date().timeIntervalSince(self.lastChange) > 1.6 else { return }
                    self.finishNow()
                }
            }
        }
    }

    /// Ends the take and delivers what was heard.
    func finishNow() { request?.endAudio(); end(error: nil) }

    /// Ends the take without delivering it.
    func stop() { onEnd = nil; end(error: nil) }

    private func end(error: String?) {
        silenceTimer?.invalidate()
        silenceTimer = nil
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        task?.cancel()
        task = nil
        request = nil
        let callback = onEnd
        onEnd = nil
        callback?(error == nil ? latest : nil, error)
    }

    private static func authorized() async -> Bool {
        let speech = await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
        let mic = await AVCaptureDevice.requestAccess(for: .audio)
        return speech && mic
    }

    nonisolated private static func rms(_ buffer: AVAudioPCMBuffer) -> CGFloat {
        guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<Int(buffer.frameLength) { sum += data[i] * data[i] }
        let rms = sqrt(sum / Float(buffer.frameLength))
        return CGFloat(min(1, rms * 12))
    }
}
