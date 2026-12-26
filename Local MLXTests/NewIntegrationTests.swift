import AVFoundation
import Foundation
import Synchronization
import Testing
@testable import Local_MLX

struct TextSummarizerTests {
    @Test func piecesKeepTheWholeTextWithinTheLimit() {
        let text = String(repeating: "alpha beta gamma\n", count: 200)
        let pieces = TextSummarizer.pieces(of: text, maximumLength: 300)

        #expect(pieces.joined() == text)
        #expect(pieces.allSatisfy { $0.count <= 300 })
        #expect(pieces.dropLast().allSatisfy { $0.hasSuffix("\n") })
    }

    @Test func textWithoutBreaksIsStillCut() {
        let pieces = TextSummarizer.pieces(of: String(repeating: "a", count: 25), maximumLength: 10)

        #expect(pieces.map(\.count) == [10, 10, 5])
    }

    @Test func shortTextIsSummarizedInOneRequest() async throws {
        let prompts = Mutex<[String]>([])
        let summarizer = TextSummarizer(respond: { prompt in
            prompts.withLock { $0.append(prompt) }
            return "summary"
        })

        let summary = try await summarizer.summarize("A short note.", instruction: "Summarize.")

        #expect(summary == "summary")
        #expect(prompts.withLock { $0 } == ["Summarize.\n\nA short note."])
    }

    @Test func longTextIsCondensedBeforeTheFinalRequest() async throws {
        let prompts = Mutex<[String]>([])
        var summarizer = TextSummarizer(respond: { prompt in
            prompts.withLock { $0.append(prompt) }
            return "note"
        })
        summarizer.pieceLength = 100

        _ = try await summarizer.summarize(String(repeating: "word ", count: 60), instruction: "Summarize.")

        let sent = prompts.withLock { $0 }
        #expect(sent.count == 4)
        #expect(sent.last == "Summarize.\n\nnote\n\nnote\n\nnote")
    }
}

struct EndOfSpeechDetectorTests {
    private func run(
        _ detector: inout EndOfSpeechDetector,
        level: Float,
        seconds: Double
    ) -> EndOfSpeechDetector.Verdict? {
        for _ in 0..<Int((seconds / 0.02).rounded()) {
            if let verdict = detector.process(level: level, duration: 0.02) { return verdict }
        }
        return nil
    }

    @Test func aPauseAfterSpeechEndsTheTurnOnce() {
        var detector = EndOfSpeechDetector()

        #expect(run(&detector, level: 0.001, seconds: 1) == nil)
        #expect(run(&detector, level: 0.1, seconds: 2) == nil)
        #expect(run(&detector, level: 0.001, seconds: 2) == .finished)
        #expect(run(&detector, level: 0.001, seconds: 2) == nil)
    }

    @Test func silenceAloneIsReportedAsNothingHeard() {
        var detector = EndOfSpeechDetector()

        #expect(run(&detector, level: 0.001, seconds: 12) == .nothingHeard)
    }

    @Test func speakingFromTheFirstBufferIsHeard() {
        var detector = EndOfSpeechDetector()

        #expect(run(&detector, level: 0.08, seconds: 2) == nil)
        #expect(run(&detector, level: 0.001, seconds: 2) == .finished)
    }
}

struct AudioChunkingTests {
    @Test func theWindowEndsInTheQuietestPart() {
        var samples = [Float](repeating: 0.5, count: 1_000)
        samples.replaceSubrange(700..<800, with: repeatElement(0, count: 100))

        let cut = AudioChunking.cutIndex(in: samples, step: 100, searchLength: 500)

        #expect(cut == 750)
    }

    @Test func aRecordingIsReadInWindowsAtSixteenKilohertz() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "tone.wav")
        try writeTone(to: url, seconds: 5, sampleRate: 32_000)

        let reader = try AudioChunkReader(url: url, windowSeconds: 2)
        var total = 0
        var windows = 0
        var fraction = 0.0
        while let chunk = try await reader.next() {
            #expect(chunk.samples.count <= 32_000)
            total += chunk.samples.count
            windows += 1
            fraction = chunk.fraction
        }

        #expect(windows >= 3)
        #expect(abs(total - 80_000) < 500)
        #expect(fraction == 1)
    }

    private func writeTone(to url: URL, seconds: Double, sampleRate: Double) throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1))
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        let frames = AVAudioFrameCount(seconds * sampleRate)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        buffer.frameLength = frames
        let channel = try #require(buffer.floatChannelData)[0]
        for index in 0..<Int(frames) {
            channel[index] = sin(Float(index) * 0.05) * 0.3
        }
        try file.write(from: buffer)
    }
}

@MainActor
struct VoiceConversationTests {
    @MainActor
    private final class Script {
        var turns: [String]
        var spoken: [String] = []
        var silenced = 0

        init(_ turns: [String]) { self.turns = turns }

        func io(reply: @escaping (String) throws -> String = { "Re: \($0)" }) -> VoiceConversationIO {
            VoiceConversationIO(
                prepare: {},
                listen: { self.turns.isEmpty ? "" : self.turns.removeFirst() },
                reply: { words, _ in try reply(words) },
                speak: { self.spoken.append($0) },
                silence: { self.silenced += 1 }
            )
        }
    }

    @Test func eachTurnIsAnsweredAndReadUntilNothingIsHeard() async {
        let script = Script(["Hello", "  ", "And then?"])
        let conversation = VoiceConversation(io: script.io())

        conversation.start()
        await conversation.finished()

        #expect(script.spoken == ["Re: Hello", "Re: And then?"])
        #expect(conversation.heard == "And then?")
        guard case .paused = conversation.phase else {
            Issue.record("Expected a pause, got \(conversation.phase)")
            return
        }
    }

    @Test func aFailedReplyPausesWithItsReason() async {
        let script = Script(["Hello"])
        let conversation = VoiceConversation(io: script.io { _ in throw VoiceConversationError.busy })

        conversation.start()
        await conversation.finished()

        #expect(script.spoken.isEmpty)
        #expect(conversation.phase == .paused(VoiceConversationError.busy.localizedDescription))
    }

    @Test func endingStopsAudioAndReadsNothingMore() async {
        let script = Script(["Hello"])
        let conversation = VoiceConversation(io: script.io())

        conversation.start()
        conversation.end()
        await Task.yield()

        #expect(conversation.phase == .ended)
        #expect(script.silenced >= 1)
        #expect(script.spoken.isEmpty)
    }
}

#if os(macOS)
struct QuickAskShortcutTests {
    @Test func theStoredChoiceFallsBackToTheDefault() throws {
        let name = "QuickAskShortcutTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }

        #expect(QuickAskShortcut.stored(in: defaults) == .optionShiftSpace)
        defaults.set("off", forKey: QuickAskShortcut.preferenceKey)
        #expect(QuickAskShortcut.stored(in: defaults) == .off)
        #expect(QuickAskShortcut.off.carbonKeys == nil)
    }

    /// The test host is sandboxed like the app, so this shows the registration is allowed.
    @MainActor @Test func theSystemAcceptsTheShortcutInTheSandbox() {
        let hotKey = GlobalHotKey {}

        #expect(hotKey.register(.controlOptionCommandSpace))
        #expect(hotKey.register(.off))
    }
}
#endif
