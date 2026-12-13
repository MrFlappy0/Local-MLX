import Foundation
import Testing
@testable import Local_MLX

@Suite("Hugging Face model center policies")
struct ModelCenterServiceTests {
    @Test("validates repository identifiers before using them as Hub paths")
    func repositoryIdentifierMustHaveTwoSafeComponents() {
        #expect(ModelCenterCatalogPolicy.isSafeRepositoryID("mlx-community/Qwen3-4B-4bit"))
        #expect(!ModelCenterCatalogPolicy.isSafeRepositoryID("../model"))
        #expect(!ModelCenterCatalogPolicy.isSafeRepositoryID("author/model/extra"))
        #expect(!ModelCenterCatalogPolicy.isSafeRepositoryID("author/../model"))
        #expect(!ModelCenterCatalogPolicy.isSafeRepositoryID("author/model?download=true"))
    }

    @Test("shows only explicitly public Hub repositories")
    func filtersPrivateOrUnknownVisibility() {
        #expect(ModelCenterCatalogPolicy.isPublicRepository(.public))
        #expect(!ModelCenterCatalogPolicy.isPublicRepository(.private))
        #expect(!ModelCenterCatalogPolicy.isPublicRepository(nil))
    }

    @Test("requires config, safetensors weights, and a tokenizer accepted by the library")
    func requiresSupportedModelFileSet() {
        #expect(
            ModelCenterCatalogPolicy.downloadFiles(from: [
                "config.json", "model.safetensors", "tokenizer.json",
            ]) == ["config.json", "model.safetensors", "tokenizer.json"]
        )
        #expect(
            ModelCenterCatalogPolicy.downloadFiles(from: [
                "config.json", "model.safetensors",
            ]) == nil
        )
        #expect(
            ModelCenterCatalogPolicy.downloadFiles(from: [
                "model.safetensors", "tokenizer.json",
            ]) == nil
        )
    }

    @Test("selects sharded weights and tokenizer metadata without repository code or unsafe paths")
    func filtersSnapshotFiles() {
        let files = ModelCenterCatalogPolicy.downloadFiles(from: [
            "README.md",
            "config.json",
            "generation_config.json",
            "model-00001-of-00002.safetensors",
            "model-00002-of-00002.safetensors",
            "model.safetensors.index.json",
            "tokenizer.json",
            "modeling_mlx.py",
            "nested/extra.safetensors",
            "../outside.safetensors",
            "bad[pattern].safetensors",
        ])

        #expect(
            files == [
                "config.json",
                "generation_config.json",
                "model-00001-of-00002.safetensors",
                "model-00002-of-00002.safetensors",
                "model.safetensors.index.json",
                "tokenizer.json",
            ]
        )
    }

    @Test("estimates only selected snapshot files and separates weight bytes")
    func estimatesSelectedFileSizes() {
        let estimate = ModelCenterCatalogPolicy.estimateSizes(
            from: [
                ModelFileSize(name: "config.json", sizeBytes: 50),
                ModelFileSize(name: "model.safetensors", sizeBytes: 1_000),
                ModelFileSize(name: "tokenizer.json", sizeBytes: 250),
                ModelFileSize(name: "README.md", sizeBytes: 10_000),
            ],
            selectedFiles: ["config.json", "model.safetensors", "tokenizer.json"]
        )

        #expect(estimate.totalBytes == 1_300)
        #expect(estimate.weightBytes == 1_000)
    }

    @Test("returns a cautious fit estimate for the current device memory")
    func estimatesMemoryFit() {
        let physicalMemory: UInt64 = 16_000_000_000

        #expect(
            ModelCenterCatalogPolicy.memoryFit(
                weightBytes: 1_000_000_000,
                physicalMemoryBytes: physicalMemory
            ) == .likelyFits
        )
        #expect(
            ModelCenterCatalogPolicy.memoryFit(
                weightBytes: 5_000_000_000,
                physicalMemoryBytes: physicalMemory
            ) == .tight
        )
        #expect(
            ModelCenterCatalogPolicy.memoryFit(
                weightBytes: 7_000_000_000,
                physicalMemoryBytes: physicalMemory
            ) == .mayExceed
        )
        #expect(
            ModelCenterCatalogPolicy.memoryFit(
                weightBytes: nil,
                physicalMemoryBytes: physicalMemory
            ) == .unknown
        )
    }

    @Test("registers a downloaded snapshot into UUID-owned model storage")
    func registersDownloadedSnapshot() async throws {
        let temporaryDirectory = try ModelCenterTemporaryDirectory()
        let libraryRoot = temporaryDirectory.url.appendingPathComponent("library", isDirectory: true)
        let snapshotURL = temporaryDirectory.url.appendingPathComponent("snapshot", isDirectory: true)
        try FileManager.default.createDirectory(at: snapshotURL, withIntermediateDirectories: true)
        try Data(#"{"model_type":"llama"}"#.utf8)
            .write(to: snapshotURL.appendingPathComponent("config.json"))
        try Data("weights".utf8)
            .write(to: snapshotURL.appendingPathComponent("model.safetensors"))
        try Data("{}".utf8)
            .write(to: snapshotURL.appendingPathComponent("tokenizer.json"))

        let repository = ModelLibraryRepository(rootURL: libraryRoot)
        let model = try await repository.importDownloadedModel(
            from: snapshotURL,
            displayName: "mlx-community/Test-Model"
        )
        let snapshot = try await repository.load()
        let registeredURL = try await repository.directoryURL(for: model)

        #expect(snapshot.models.map(\.id) == [model.id])
        #expect(model.name == "mlx-community/Test-Model")
        #expect(model.directoryName == model.id.uuidString)
        #expect(registeredURL.deletingLastPathComponent().standardizedFileURL == libraryRoot.standardizedFileURL)
        #expect(FileManager.default.fileExists(atPath: registeredURL.appendingPathComponent("model.safetensors").path))
    }

    @Test("parses quantization badges from repository identifiers without false positives")
    func parsesQuantizationLabels() {
        #expect(ModelCenterCatalogPolicy.quantizationLabel(for: "lmstudio-community/gemma-4-E4B-it-MLX-4bit") == "4-bit")
        #expect(ModelCenterCatalogPolicy.quantizationLabel(for: "mlx-community/Qwen3-8B-8-bit") == "8-bit")
        #expect(ModelCenterCatalogPolicy.quantizationLabel(for: "prism-ml/Ternary-Bonsai-27B-mlx-2bit") == "2-bit")
        #expect(ModelCenterCatalogPolicy.quantizationLabel(for: "mlx-community/Llama-3.2-3B-Instruct-bf16") == "BF16")
        #expect(ModelCenterCatalogPolicy.quantizationLabel(for: "mlx-community/gemma-4-26B-A4B") == nil)
    }

    @Test("formats parameter counts and estimates required RAM from weights")
    func formatsParametersAndEstimatesRAM() {
        #expect(ModelCenterCatalogPolicy.formattedParameterCount(7_996_156_490) == "8B")
        #expect(ModelCenterCatalogPolicy.formattedParameterCount(1_520_000_000) == "1.5B")
        #expect(ModelCenterCatalogPolicy.formattedParameterCount(500_000_000) == "500M")
        #expect(ModelCenterCatalogPolicy.estimatedRequiredRAMBytes(weightBytes: 4_000_000_000) == 6_000_000_000)
        #expect(ModelCenterCatalogPolicy.estimatedRequiredRAMBytes(weightBytes: nil) == nil)
    }
}

private final class ModelCenterTemporaryDirectory {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Local-MLX-Center-Tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}
