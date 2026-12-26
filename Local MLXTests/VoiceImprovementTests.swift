import Foundation
import Testing
@testable import Local_MLX

struct SpokenLanguageTests {
    @Test func automaticKeepsTheRegionOfTheFirstSupportedLanguage() {
        #expect(SpokenLanguage.automatic(preferred: ["fr-CH", "en-US"]) == "fr-CH")
        #expect(SpokenLanguage.automatic(preferred: ["nl-NL", "de-DE"]) == "de-DE")
        #expect(SpokenLanguage.automatic(preferred: ["es"]) == "es-ES")
        #expect(SpokenLanguage.automatic(preferred: []) == "en-US")
    }

    @Test func aChosenLanguageWinsOverTheDevice() {
        #expect(SpokenLanguage.locale(stored: "ja-JP", preferred: ["fr-FR"]).identifier == "ja-JP")
        #expect(SpokenLanguage.locale(stored: "", preferred: ["fr-FR"]).identifier == "fr-FR")
        #expect(SpokenLanguage.closest(to: Locale(identifier: "fr-CA")) == "fr-FR")
    }
}

struct SystemVoiceTests {
    private let voices: [SystemVoice.Candidate] = [
        .init(identifier: "compact", language: "fr-FR", quality: 1),
        .init(identifier: "enhanced-fr", language: "fr-FR", quality: 2),
        .init(identifier: "premium-ca", language: "fr-CA", quality: 3),
        .init(identifier: "premium-fr", language: "fr-FR", quality: 3),
        .init(identifier: "joke", language: "en-US", quality: 3, isNovelty: true),
    ]

    @Test func theBestQualityWinsAndTheRegionBreaksTies() {
        #expect(SystemVoice.bestIdentifier(languageCode: "fr", preferred: "fr-FR", among: voices) == "premium-fr")
        #expect(SystemVoice.bestIdentifier(languageCode: "fr", preferred: "fr-CA", among: voices) == "premium-ca")
    }

    @Test func standardAndNoveltyVoicesAreLeftToTheSystem() {
        #expect(SystemVoice.bestIdentifier(languageCode: "en", preferred: "en-US", among: voices) == nil)
    }
}

struct SpokenSentencesTests {
    @Test func onlyFinishedSentencesAreReadWhileWriting() {
        var sentences = SpokenSentences()
        #expect(sentences.new(in: "First one. Second", isFinal: false) == ["First one."])
        #expect(sentences.new(in: "First one. Second one. Thi", isFinal: false) == ["Second one."])
        #expect(sentences.new(in: "First one. Second one. Third.", isFinal: true) == ["Third."])
        #expect(sentences.new(in: "First one. Second one. Third.", isFinal: true).isEmpty)
    }

    @Test func codeIsNeverRead() {
        var sentences = SpokenSentences()
        #expect(sentences.new(in: "Run this. ```swift\nlet a = 1.", isFinal: true) == ["Run this."])
        #expect(sentences.new(in: "Run this. ```swift\nlet a = 1.\n``` Then stop.", isFinal: true) == ["Then stop."])
    }
}

struct TranscriptTextTests {
    @Test func aLongPauseStartsAParagraph() {
        #expect(AudioFileTranscriber.appending("Hello.", to: "", pause: 3) == "Hello.")
        #expect(AudioFileTranscriber.appending(" How are you?", to: "Hello.", pause: 0.2) == "Hello. How are you?")
        #expect(AudioFileTranscriber.appending(" Next topic.", to: "Hello.", pause: 2) == "Hello.\n\nNext topic.")
        #expect(AudioFileTranscriber.appending("  ", to: "Hello.", pause: 2) == "Hello.")
    }
}

struct PointerGazeTests {
    @Test func theAvatarLooksTowardThePointer() {
        let center = CGPoint(x: 100, y: 100)
        #expect(PointerFollowingAvatar.gaze(from: center, to: nil) == .zero)
        #expect(PointerFollowingAvatar.gaze(from: center, to: CGPoint(x: 230, y: 100)) == CGSize(width: 0.5, height: 0))
        // Far away it looks no further than the edge of its visor.
        #expect(PointerFollowingAvatar.gaze(from: center, to: CGPoint(x: 100, y: -5_000)) == CGSize(width: 0, height: -1))
    }
}

@MainActor
struct DictationModelTests {
    @Test func anInstalledModelIsOnlyUsedForLanguagesItKnows() throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "DictationModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = try #require(VoiceModelCatalog.model(id: "parakeet-v3"))
        let folder = root.appending(path: model.id, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appending(path: NeuralVoiceEngine.installedMarkerName))

        let store = VoiceModelStore(rootDirectory: root, defaults: defaults)
        store.select(model)

        #expect(store.dictationModel(for: Locale(identifier: "fr-FR"))?.id == model.id)
        #expect(store.dictationModel(for: Locale(identifier: "ja-JP")) == nil)
        #expect(VoiceModelCatalog.model(id: "qwen3-asr")?.languageHint(for: "fr") == "French")
    }
}

@MainActor
struct StreamedConversationTests {
    @MainActor private final class Script {
        var turns = ["Tell me."]
        var spoken: [String] = []
        /// Sentences already read when the reply was complete.
        var readBeforeTheEnd = 0

        var io: VoiceConversationIO {
            VoiceConversationIO(
                prepare: {},
                listen: { self.turns.isEmpty ? "" : self.turns.removeFirst() },
                reply: { _, onText in
                    onText("One. Two")
                    for _ in 0..<50 where self.spoken.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
                    self.readBeforeTheEnd = self.spoken.count
                    return "One. Two. Three."
                },
                speak: { self.spoken.append($0) },
                silence: {},
                speaksWhileWriting: { true }
            )
        }
    }

    @Test func sentencesAreReadInOrderBeforeTheReplyEnds() async {
        let script = Script()
        let conversation = VoiceConversation(io: script.io)

        conversation.start()
        await conversation.finished()

        #expect(script.readBeforeTheEnd == 1)
        #expect(script.spoken == ["One.", "Two.", "Three."])
        #expect(conversation.answer == "One. Two. Three.")
    }
}
