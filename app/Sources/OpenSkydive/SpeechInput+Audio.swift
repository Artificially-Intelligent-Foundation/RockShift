// Audio helpers of SpeechInput: microphone and speech permission, the level of a buffer, and a recording played
// into a take in place of the microphone (scripted end-to-end checks, OPENSKYDIVE_VOICE_FILE).
import AVFoundation
import Speech

extension SpeechInput {
    /// Reads an audio file in real time (100 ms buffers), then 3 s of silence, into a recognizer sink.
    nonisolated static func feed(file url: URL, into sink: @escaping (AVAudioPCMBuffer) -> Void) {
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


    static func authorized(speech needsSpeech: Bool) async -> Bool {
        if needsSpeech {
            let speech = await withCheckedContinuation { c in
                SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
            }
            guard speech else { return false }
        }
        return await AVCaptureDevice.requestAccess(for: .audio)
    }

    nonisolated static func rms(_ buffer: AVAudioPCMBuffer) -> CGFloat {
        guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<Int(buffer.frameLength) { sum += data[i] * data[i] }
        let rms = sqrt(sum / Float(buffer.frameLength))
        return CGFloat(min(1, rms * 12))
    }
}
