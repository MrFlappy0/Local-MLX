import Foundation
import Testing
@testable import Local_MLX

@MainActor
struct VoiceModelTests {
    @Test func catalogIsConsistent() {
        #expect(Set(VoiceModelCatalog.all.map(\.id)).count == VoiceModelCatalog.all.count)
        #expect(VoiceModelCatalog.all.allSatisfy { $0.repository.split(separator: "/").count == 2 })
        #expect(VoiceModelCatalog.model(id: VoiceModelCatalog.systemID) == nil)
        #expect(!VoiceModelCatalog.models(of: .voice).isEmpty)
        #expect(!VoiceModelCatalog.models(of: .dictation).isEmpty)
    }

    @Test func onlyInstalledModelsCanBeSelected() throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let suite = "VoiceModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suite)
        }
        let model = try #require(VoiceModelCatalog.model(id: "soprano"))
        let store = VoiceModelStore(rootDirectory: root, defaults: defaults)
        store.select(model)
        #expect(store.selectedModel(of: .voice) == nil)

        try FileManager.default.createDirectory(at: store.directory(for: model), withIntermediateDirectories: true)
        try Data().write(to: store.directory(for: model).appending(path: ".installed"))
        store.refresh()
        #expect(store.selectedModel(of: .voice) == model)
        #expect(store.selectedModel(of: .dictation) == nil)
    }

    @Test func repliesAreSplitIntoSentences() {
        #expect(NeuralSpeechPlayer.sentences(in: "First one. Second one!  ") == ["First one.", "Second one!"])
        #expect(NeuralSpeechPlayer.sentences(in: "   ").isEmpty)
    }

    @Test func recordingsAreResampledForTranscription() throws {
        let samples = [Float](repeating: 0.1, count: 48_000)
        let resampled = try OnDeviceSpeechInput.resample(samples, from: 48_000, to: 16_000)
        #expect(abs(resampled.count - 16_000) < 200)
        #expect(try OnDeviceSpeechInput.resample([], from: 48_000, to: 16_000).isEmpty)
    }
}
