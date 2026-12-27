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
    private var meter: Task<Void, Never>?

    /// How often the loudness of the queued audio is reported.
    private static let meterInterval = 0.05

    init() {
        engine.attach(node)
    }

    func speak(
        _ segments: [SpeechSegment],
        with model: VoiceModel,
        directory: URL,
        onLevel: @escaping @MainActor @Sendable (Double) -> Void = { _ in },
        completion: @escaping @MainActor (String?) -> Void
    ) {
        stop()
        task = Task {
            var lastBuffer: Task<Void, Never>?
            do {
                let sentences = segments.flatMap { segment in
                    let language = Locale(identifier: "en").localizedString(forLanguageCode: segment.languageCode)
                    return Self.sentences(in: segment.text).map {
                        (text: $0, language: language, speaker: model.speaker(for: segment.languageCode))
                    }
                }
                for sentence in sentences {
                    try Task.checkCancellation()
                    #if os(iOS)
                    // iOS does not allow GPU work from a background app.
                    guard UIApplication.shared.applicationState != .background else { break }
                    #endif
                    let audio = try await NeuralVoiceEngine.shared.synthesize(
                        sentence.text, with: model, directory: directory,
                        language: model.speakers.isEmpty ? sentence.language : nil,
                        speaker: sentence.speaker
                    )
                    try Task.checkCancellation()
                    lastBuffer = try schedule(audio.samples, sampleRate: audio.sampleRate) ?? lastBuffer
                    follow(audio.samples, sampleRate: audio.sampleRate, onLevel: onLevel)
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
        meter?.cancel()
        meter = nil
        node.stop()
        engine.stop()
    }

    /// Reports the loudness of one queued sentence, after the sentences queued before it.
    private func follow(_ samples: [Float], sampleRate: Double, onLevel: @escaping @MainActor @Sendable (Double) -> Void) {
        let levels = Self.levels(of: samples, window: Int(sampleRate * Self.meterInterval))
        let previous = meter
        meter = Task {
            await withTaskCancellationHandler { await previous?.value } onCancel: { previous?.cancel() }
            for level in levels {
                guard !Task.isCancelled else { return }
                onLevel(level)
                try? await Task.sleep(for: .seconds(Self.meterInterval))
            }
            if !Task.isCancelled { onLevel(0) }
        }
    }

    /// Loudness from 0 to 1 of each window of samples.
    nonisolated static func levels(of samples: [Float], window: Int) -> [Double] {
        guard window > 0 else { return [] }
        return stride(from: 0, to: samples.count, by: window).map { start in
            let slice = samples[start..<min(start + window, samples.count)]
            let power = slice.reduce(Float(0)) { $0 + $1 * $1 } / Float(slice.count)
            let level = Double(power.squareRoot()) * 6
            return level.isFinite ? min(max(level, 0), 1) : 0
        }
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
