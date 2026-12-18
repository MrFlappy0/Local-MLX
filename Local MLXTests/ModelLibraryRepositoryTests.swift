import Foundation
import Testing
@testable import Local_MLX

@Suite("Model library repository")
struct ModelLibraryRepositoryTests {
    @Test("accepts a complete sharded model folder")
    func acceptsCompleteShardedFolder() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        let modelFolder = temporaryDirectory.url.appendingPathComponent("sharded-model", isDirectory: true)
        try FileManager.default.createDirectory(at: modelFolder, withIntermediateDirectories: true)
        try writeValidConfiguration(to: modelFolder)
        try write("{}", named: "tokenizer.json", in: modelFolder)

        let shards = ["model-00001-of-00002.safetensors", "model-00002-of-00002.safetensors"]
        for shard in shards {
            try write("weights", named: shard, in: modelFolder)
        }
        let index: [String: Any] = [
            "weight_map": [
                "model.embed_tokens.weight": shards[0],
                "lm_head.weight": shards[1],
            ],
        ]
        let indexData = try JSONSerialization.data(withJSONObject: index)
        try indexData.write(to: modelFolder.appendingPathComponent("model.safetensors.index.json"))

        let repository = ModelLibraryRepository(rootURL: temporaryDirectory.url.appendingPathComponent("library"))
        _ = try await repository.validateModelFolder(at: modelFolder)
    }

    @Test("rejects a folder without tokenizer files")
    func rejectsMissingTokenizer() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        let modelFolder = temporaryDirectory.url.appendingPathComponent("no-tokenizer", isDirectory: true)
        try FileManager.default.createDirectory(at: modelFolder, withIntermediateDirectories: true)
        try writeValidConfiguration(to: modelFolder)
        try write("weights", named: "model.safetensors", in: modelFolder)

        let repository = ModelLibraryRepository(rootURL: temporaryDirectory.url.appendingPathComponent("library"))
        do {
            _ = try await repository.validateModelFolder(at: modelFolder)
            Issue.record("A model folder without tokenizer files was accepted.")
        } catch {
            #expect(error.localizedDescription.contains("needs config.json"))
        }
    }

    @Test("rejects a shard index that names a missing weight file")
    func rejectsIncompleteShardIndex() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        let modelFolder = temporaryDirectory.url.appendingPathComponent("incomplete-shards", isDirectory: true)
        try FileManager.default.createDirectory(at: modelFolder, withIntermediateDirectories: true)
        try writeValidConfiguration(to: modelFolder)
        try write("{}", named: "tokenizer.json", in: modelFolder)
        try write("weights", named: "model-00001-of-00002.safetensors", in: modelFolder)
        let index: [String: Any] = [
            "weight_map": ["model.embed_tokens.weight": "model-00002-of-00002.safetensors"],
        ]
        let indexData = try JSONSerialization.data(withJSONObject: index)
        try indexData.write(to: modelFolder.appendingPathComponent("model.safetensors.index.json"))

        let repository = ModelLibraryRepository(rootURL: temporaryDirectory.url.appendingPathComponent("library"))
        do {
            _ = try await repository.validateModelFolder(at: modelFolder)
            Issue.record("An index referencing a missing weight shard was accepted.")
        } catch {
            #expect(error.localizedDescription.contains("invalid model configuration"))
        }
    }

    @Test("rejects a configuration without a model type")
    func rejectsConfigurationWithoutModelType() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        let modelFolder = temporaryDirectory.url.appendingPathComponent("untyped-model", isDirectory: true)
        try FileManager.default.createDirectory(at: modelFolder, withIntermediateDirectories: true)
        try write(#"{"architectures":["LlamaForCausalLM"]}"#, named: "config.json", in: modelFolder)
        try write("{}", named: "tokenizer.json", in: modelFolder)
        try write("weights", named: "model.safetensors", in: modelFolder)

        let repository = ModelLibraryRepository(rootURL: temporaryDirectory.url.appendingPathComponent("library"))
        do {
            _ = try await repository.validateModelFolder(at: modelFolder)
            Issue.record("A configuration without model_type was accepted.")
        } catch {
            #expect(error.localizedDescription.contains("invalid model configuration"))
        }
    }

    @Test("rejects a vision-language architecture from the text-only importer")
    func rejectsVisionLanguageModel() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        let modelFolder = temporaryDirectory.url.appendingPathComponent("vision-model", isDirectory: true)
        try FileManager.default.createDirectory(at: modelFolder, withIntermediateDirectories: true)
        try write(
            #"{"model_type":"llava","architectures":["LlavaForConditionalGeneration"]}"#,
            named: "config.json",
            in: modelFolder
        )
        try write("{}", named: "tokenizer.json", in: modelFolder)
        try write("weights", named: "model.safetensors", in: modelFolder)

        let repository = ModelLibraryRepository(rootURL: temporaryDirectory.url.appendingPathComponent("library"))
        do {
            _ = try await repository.validateModelFolder(at: modelFolder)
            Issue.record("A vision-language model was accepted by the text-only importer.")
        } catch {
            #expect(error.localizedDescription.contains("vision-language model"))
        }
    }

    @Test("rejects symbolic links inside a model folder")
    func rejectsSymbolicLinksInModelFolder() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        let modelFolder = temporaryDirectory.url.appendingPathComponent("snapshot-with-symlink", isDirectory: true)
        try FileManager.default.createDirectory(at: modelFolder, withIntermediateDirectories: true)
        try writeValidConfiguration(to: modelFolder)
        try write("{}", named: "tokenizer.json", in: modelFolder)
        let weightsURL = modelFolder.appendingPathComponent("model.safetensors")
        try Data("weights".utf8).write(to: weightsURL)
        let nestedFolder = modelFolder.appendingPathComponent("nested", isDirectory: true)
        try FileManager.default.createDirectory(at: nestedFolder, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: nestedFolder.appendingPathComponent("weights.safetensors"),
            withDestinationURL: weightsURL
        )

        let repository = ModelLibraryRepository(rootURL: temporaryDirectory.url.appendingPathComponent("library"))
        do {
            _ = try await repository.validateModelFolder(at: modelFolder)
            Issue.record("A model folder containing a symbolic link was accepted.")
        } catch {
            #expect(error.localizedDescription.contains("Export or copy the Hugging Face snapshot"))
        }
    }

    @Test("filters missing and escaping directories and repairs a stale selection")
    func loadFiltersUnsafeEntriesAndRepairsSelection() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        let libraryRoot = temporaryDirectory.url.appendingPathComponent("library", isDirectory: true)
        let outsideFolder = temporaryDirectory.url.appendingPathComponent("outside", isDirectory: true)
        try FileManager.default.createDirectory(at: libraryRoot, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outsideFolder, withIntermediateDirectories: true)

        let valid = makeModel()
        let missing = makeModel()
        let escaping = makeModel(directoryName: "../outside")
        try FileManager.default.createDirectory(
            at: libraryRoot.appendingPathComponent(valid.directoryName, isDirectory: true),
            withIntermediateDirectories: true
        )
        try writeIndex([valid, missing, escaping], selectedModelID: missing.id, to: libraryRoot)

        let repository = ModelLibraryRepository(rootURL: libraryRoot)
        let snapshot = try await repository.load()

        #expect(snapshot.models.map(\.id) == [valid.id])
        #expect(snapshot.selectedModelID == valid.id)
    }

    @Test("persists a selected model in the injected library root")
    func selectionPersistsAcrossLoads() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        let libraryRoot = temporaryDirectory.url.appendingPathComponent("library", isDirectory: true)
        let first = makeModel()
        let second = makeModel()
        for model in [first, second] {
            try FileManager.default.createDirectory(
                at: libraryRoot.appendingPathComponent(model.directoryName, isDirectory: true),
                withIntermediateDirectories: true
            )
        }
        try writeIndex([first, second], selectedModelID: first.id, to: libraryRoot)

        let repository = ModelLibraryRepository(rootURL: libraryRoot)
        let selected = try await repository.selectModel(withID: second.id)
        let reloaded = try await repository.load()
        let directoryURL = try await repository.directoryURL(for: second)

        #expect(selected.selectedModelID == second.id)
        #expect(reloaded.selectedModelID == second.id)
        #expect(reloaded.models.map(\.id) == [first.id, second.id])
        #expect(directoryURL.standardizedFileURL == libraryRoot.appendingPathComponent(second.directoryName).standardizedFileURL)
    }

    @Test("does not resolve a model directory outside the library root")
    func directoryURLRejectsPathTraversal() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        let libraryRoot = temporaryDirectory.url.appendingPathComponent("library", isDirectory: true)
        let outsideFolder = temporaryDirectory.url.appendingPathComponent("outside", isDirectory: true)
        try FileManager.default.createDirectory(at: libraryRoot, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outsideFolder, withIntermediateDirectories: true)
        let repository = ModelLibraryRepository(rootURL: libraryRoot)
        let escaping = makeModel(directoryName: "../outside")

        do {
            _ = try await repository.directoryURL(for: escaping)
            Issue.record("A model path outside the library root was resolved.")
        } catch {
            #expect(error.localizedDescription.contains("no longer available"))
        }
    }
}

private final class TemporaryDirectory {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Local-MLX-Tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}

private func makeModel(directoryName: String? = nil) -> LocalModel {
    let id = UUID()
    return LocalModel(
        id: id,
        name: "Fixture model",
        directoryName: directoryName ?? id.uuidString,
        importedAt: Date(timeIntervalSince1970: 0)
    )
}

private func writeIndex(_ models: [LocalModel], selectedModelID: UUID?, to libraryRoot: URL) throws {
    try FileManager.default.createDirectory(at: libraryRoot, withIntermediateDirectories: true)
    let data = try JSONEncoder().encode(ModelLibraryIndex(models: models, selectedModelID: selectedModelID))
    try data.write(to: libraryRoot.appendingPathComponent("library.json"), options: .atomic)
}

private func writeValidConfiguration(to modelFolder: URL) throws {
    try write(#"{"model_type":"llama"}"#, named: "config.json", in: modelFolder)
}

private func write(_ value: String, named fileName: String, in directory: URL) throws {
    try Data(value.utf8).write(to: directory.appendingPathComponent(fileName))
}
