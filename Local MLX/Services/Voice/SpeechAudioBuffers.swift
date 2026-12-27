import AVFoundation
import Speech
import Synchronization

nonisolated final class SendableRecognitionRequestBox: @unchecked Sendable {
    private let request: SFSpeechAudioBufferRecognitionRequest

    init(_ request: SFSpeechAudioBufferRecognitionRequest) {
        self.request = request
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        request.append(buffer)
    }
}

/// Keeps the recorded mono samples for an installed transcriber, which works on the whole recording.
nonisolated final class RecordedSamples: Sendable {
    private let storage = Mutex<[Float]>([])

    func append(_ buffer: AVAudioPCMBuffer) {
        guard let channel = buffer.floatChannelData?[0] else { return }
        let samples = UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))
        // Five minutes at 48 kHz bounds the memory used by a forgotten recording.
        storage.withLock { if $0.count < 14_400_000 { $0.append(contentsOf: samples) } }
    }

    var samples: [Float] { storage.withLock { $0 } }
}

/// Watches the microphone level from the audio thread and says once when the turn is over.
nonisolated final class EndOfSpeechWatcher: Sendable {
    struct Reading: Sendable {
        let level: Float
        let verdict: EndOfSpeechDetector.Verdict?
    }

    private let state = Mutex((detector: EndOfSpeechDetector(pause: ReplyPause.current.seconds), unreported: 0.0))

    /// A reading about ten times a second, and at once when the turn ends.
    func process(_ buffer: AVAudioPCMBuffer) -> Reading? {
        guard let channel = buffer.floatChannelData?[0] else { return nil }
        let level = AudioChunking.level(of: UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        let duration = Double(buffer.frameLength) / buffer.format.sampleRate
        return state.withLock { state in
            let verdict = state.detector.process(level: level, duration: duration)
            state.unreported += duration
            guard verdict != nil || state.unreported >= 0.09 else { return nil }
            state.unreported = 0
            return Reading(level: level, verdict: verdict)
        }
    }
}
