// Voice input. Two engines: Apple's Speech framework (on this Mac whenever the recognizer supports it,
// one locale per take, picked by SpeechLanguage) or Doubao streaming ASR on Volcengine (DoubaoASR,
// cloud, mixed Chinese and English, dual-pass). In continuous Doubao mode, the microphone and socket
// stay open across utterances: server VAD (definite: true) emits each finalized utterance without a
// restart gap. A silent take recycles after 45 s so neither recognizer nor socket times out.
import AVFoundation
import Speech

@MainActor
final class SpeechInput {
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var doubao: DoubaoASR?
    private var latest = ""
    private var committed: [String] = []
    private var streamingUtterances = false
    private var lastChange = Date()
    private var lastActivity = Date()
    private var generation = 0
    private var silenceTimer: Timer?
    private var finalTimer: Timer?
    private var onEnd: ((String?, String?) -> Void)?

    /// With `doubao` credentials the take goes to Volcengine; otherwise Apple's recognizer for `locale`.
    func start(locale: Locale?, doubao credentials: DoubaoASR.Credentials?, hotwords: [String] = [],
               continuous: Bool = false, onPartial: @escaping (String) -> Void,
               onUtterance: @escaping (String) -> Void = { _ in },
               onLevel: @escaping (CGFloat) -> Void, onEnd: @escaping (String?, String?) -> Void) {
        self.onEnd = onEnd
        latest = ""
        committed = []
        streamingUtterances = credentials != nil && continuous
        lastChange = Date()
        lastActivity = Date()
        generation += 1
        let take = generation
        let heard: (String, Bool) -> Void = { [weak self] text, isFinal in
            guard let self, take == self.generation else { return }
            if !text.isEmpty, text != self.latest {
                self.latest = text
                self.lastChange = Date()
                self.lastActivity = Date()
                onPartial(text)
            }
            if isFinal { self.end(error: nil) }
        }
        Task {
            guard await Self.authorized(speech: credentials == nil) else {
                end(error: "Allow Microphone and Speech Recognition in Settings to talk to OpenSkydive")
                return
            }
            guard take == generation else { return } // stopped while macOS asked for access
            var sink: (AVAudioPCMBuffer) -> Void
            if let credentials {
                let asr = DoubaoASR(
                    credentials: credentials,
                    hotwords: hotwords,
                    onPartial: { [weak self = self] partial in
                        DispatchQueue.main.async { MainActor.assumeIsolated {
                            guard let self, take == self.generation else { return }
                            let display = self.streamingUtterances ? partial
                                : (self.committed + (partial.isEmpty ? [] : [partial])).joined()
                            if display != self.latest {
                                self.latest = display
                                self.lastChange = Date()
                                self.lastActivity = Date()
                                onPartial(display)
                            }
                        } }
                    },
                    onUtterance: { [weak self = self] text in
                        DispatchQueue.main.async { MainActor.assumeIsolated {
                            guard let self, take == self.generation else { return }
                            self.lastActivity = Date()
                            if self.streamingUtterances {
                                self.latest = ""
                                onPartial("")
                                onUtterance(text)
                            } else {
                                self.committed.append(text)
                                let combined = self.committed.joined()
                                self.latest = combined
                                self.lastChange = Date()
                                onPartial(combined)
                            }
                        } }
                    },
                    onFinished: { [weak self = self] in
                        DispatchQueue.main.async { MainActor.assumeIsolated {
                            guard let self, take == self.generation else { return }
                            self.end(error: nil)
                        } }
                    },
                    onError: { [weak self = self] message in
                        DispatchQueue.main.async { MainActor.assumeIsolated {
                            guard let self, take == self.generation else { return }
                            self.end(error: message)
                        } }
                    })
                doubao = asr
                sink = { asr.append($0) }
            } else {
                let recognizer = locale.flatMap { SFSpeechRecognizer(locale: $0) }
                guard let recognizer, recognizer.isAvailable else { end(error: "Speech recognition is unavailable"); return }
                let request = SFSpeechAudioBufferRecognitionRequest()
                request.shouldReportPartialResults = true
                if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
                self.request = request
                sink = { request.append($0) }
                task = recognizer.recognitionTask(with: request) { result, error in
                    let text = result?.bestTranscription.formattedString ?? ""
                    // An error (no speech, recognizer gone) ends the take with what it has, possibly nothing.
                    let isFinal = (result?.isFinal ?? false) || error != nil
                    DispatchQueue.main.async { MainActor.assumeIsolated { heard(text, isFinal) } }
                }
            }

            if let scripted = Self.scripted {
                // Scripted end-to-end check: each take plays the next recording into the same pipeline instead
                // of the microphone (OPENSKYDIVE_VOICE_FILE, paths joined by ":"); later takes hear nothing.
                startSilenceTimer()
                if take <= scripted.count { Self.feed(file: URL(fileURLWithPath: scripted[take - 1]), into: sink) }
                return
            }
            let input = engine.inputNode
            input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in
                sink(buffer)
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
            startSilenceTimer()
        }
    }

    private static let scripted = ProcessInfo.processInfo.environment["OPENSKYDIVE_VOICE_FILE"]?
        .split(separator: ":").map(String.init)

    private func startSilenceTimer() {
        silenceTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in
            MainActor.assumeIsolated {
                let idle = self.latest.isEmpty && Date().timeIntervalSince(self.lastActivity) > 45
                let paused = !self.streamingUtterances && !self.latest.isEmpty && Date().timeIntervalSince(self.lastChange) > 1.6
                guard idle || paused else { return }
                self.finishNow()
            }
        }
    }

    /// Reads an audio file in real time (100 ms buffers), then 3 s of silence, into a recognizer sink.
    nonisolated private static func feed(file url: URL, into sink: @escaping (AVAudioPCMBuffer) -> Void) {
        Thread.detachNewThread {
            guard let file = try? AVAudioFile(forReading: url) else { return }
            let format = file.processingFormat, frames = AVAudioFrameCount(format.sampleRate / 10)
            for _ in 0..<Int(file.length / Int64(frames)) + 30 {
                guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return }
                if (try? file.read(into: buffer, frameCount: frames)) == nil || buffer.frameLength == 0 {
                    buffer.frameLength = frames // silence after the recording
                    for c in 0..<Int(format.channelCount) { buffer.floatChannelData?[c].update(repeating: 0, count: Int(frames)) }
                }
                sink(buffer)
                Thread.sleep(forTimeInterval: 0.1)
            }
        }
    }

    /// Ends the take and delivers what was heard. Doubao gets up to 2 s to send its final text.
    func finishNow() {
        guard let doubao else { request?.endAudio(); end(error: nil); return }
        guard finalTimer == nil else { return }
        silenceTimer?.invalidate()
        stopAudio()
        doubao.finish()
        finalTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: false) { _ in
            MainActor.assumeIsolated { self.end(error: nil) }
        }
    }

    /// Ends the take without delivering it.
    func stop() { onEnd = nil; end(error: nil) }

    private func stopAudio() {
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
    }

    private func end(error: String?) {
        silenceTimer?.invalidate()
        silenceTimer = nil
        finalTimer?.invalidate()
        finalTimer = nil
        stopAudio()
        task?.cancel()
        task = nil
        request = nil
        doubao?.cancel()
        doubao = nil
        let callback = onEnd
        onEnd = nil
        callback?(error == nil ? latest : nil, error)
    }

    private static func authorized(speech needsSpeech: Bool) async -> Bool {
        if needsSpeech {
            let speech = await withCheckedContinuation { c in
                SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
            }
            guard speech else { return false }
        }
        return await AVCaptureDevice.requestAccess(for: .audio)
    }

    nonisolated private static func rms(_ buffer: AVAudioPCMBuffer) -> CGFloat {
        guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<Int(buffer.frameLength) { sum += data[i] * data[i] }
        let rms = sqrt(sum / Float(buffer.frameLength))
        return CGFloat(min(1, rms * 12))
    }
}
