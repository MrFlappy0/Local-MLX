@preconcurrency import AVFoundation
import NaturalLanguage
#if os(iOS)
import UIKit
#endif

/// Plays a reply with an installed voice, one sentence at a time so speech starts early.
@MainActor
final class NeuralSpeechPlayer {
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private var task: Task<Void, Never>?

    init() {
        engine.attach(node)
    }

    func speak(
        _ segments: [SpeechSegment],
        with model: VoiceModel,
        directory: URL,
        completion: @escaping @MainActor (String?) -> Void
    ) {
        stop()
        task = Task {
            var lastBuffer: Task<Void, Never>?
            do {
                let sentences = segments.flatMap { segment in
                    let language = Locale(identifier: "en").localizedString(forLanguageCode: segment.languageCode)
                    return Self.sentences(in: segment.text).map { (text: $0, language: language) }
                }
                for sentence in sentences {
                    try Task.checkCancellation()
                    #if os(iOS)
                    // iOS does not allow GPU work from a background app.
                    guard UIApplication.shared.applicationState != .background else { break }
                    #endif
                    let audio = try await NeuralVoiceEngine.shared.synthesize(
                        sentence.text, with: model, directory: directory, language: sentence.language
                    )
                    try Task.checkCancellation()
                    lastBuffer = try schedule(audio.samples, sampleRate: audio.sampleRate) ?? lastBuffer
                }
                // The voice is only needed to render: playback works from the queued samples.
                await NeuralVoiceEngine.shared.unload()
                await lastBuffer?.value
                if !Task.isCancelled { completion(nil) }
            } catch {
                await NeuralVoiceEngine.shared.unload()
                if !Task.isCancelled { completion(error.localizedDescription) }
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        node.stop()
        engine.stop()
    }

    /// Queues samples and returns a task that ends once they have been heard.
    private func schedule(_ samples: [Float], sampleRate: Double) throws -> Task<Void, Never>? {
        guard !samples.isEmpty,
              let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else {
            return nil
        }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: $0.count) }
        if !engine.isRunning {
            try engine.connectNode(node, to: engine.mainMixerNode, format: format)
            try engine.start()
        }
        let (played, continuation) = AsyncStream.makeStream(of: Void.self)
        node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { @Sendable _ in
            continuation.finish()
        }
        try node.playAudio()
        return Task { for await _ in played {} }
    }

    nonisolated static func sentences(in text: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        return tokenizer.tokens(for: text.startIndex..<text.endIndex)
            .map { text[$0].trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
