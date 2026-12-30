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
                ModelFileSize(name: "model.safetensors", sizeBytes: 99_000),
            ],
            selectedFiles: ["config.json", "model.safetensors", "tokenizer.json"]
        )

        #expect(estimate.totalBytes == 1_300)
        #expect(estimate.weightBytes == 1_000)
        #expect(
            estimate.fileSizes == [
                "config.json": 50,
                "model.safetensors": 1_000,
                "tokenizer.json": 250,
            ]
        )
    }

    @Test("prefers exact download size and falls back to known weight size")
    func choosesDownloadSortSize() {
        #expect(
            ModelCenterCatalogPolicy.downloadSortSize(
                estimatedSizeBytes: 1_300,
                estimatedWeightBytes: 1_000
            ) == 1_300
        )
        #expect(
            ModelCenterCatalogPolicy.downloadSortSize(
                estimatedSizeBytes: nil,
                estimatedWeightBytes: 1_000
            ) == 1_000
        )
        #expect(
            ModelCenterCatalogPolicy.downloadSortSize(
                estimatedSizeBytes: 0,
                estimatedWeightBytes: 1_000
            ) == 1_000
        )
        #expect(
            ModelCenterCatalogPolicy.downloadSortSize(
                estimatedSizeBytes: nil,
                estimatedWeightBytes: 0
            ) == nil
        )
    }

    @Test("caps catalog pagination and preserves the same limit for retries")
    func boundsCatalogPagination() {
        #expect(ModelCenterCatalogPolicy.nextSearchLimit(after: 60) == 120)
        #expect(ModelCenterCatalogPolicy.nextSearchLimit(after: 180) == 240)
        #expect(ModelCenterCatalogPolicy.nextSearchLimit(after: 240) == nil)
        #expect(ModelCenterCatalogPolicy.shouldOfferNextPage(hasMore: true, searchLimit: 180))
        #expect(!ModelCenterCatalogPolicy.shouldOfferNextPage(hasMore: true, searchLimit: 240))
        #expect(!ModelCenterCatalogPolicy.shouldOfferNextPage(hasMore: false, searchLimit: 60))
    }

    @Test("returns a cautious fit estimate for the current device memory")
    func estimatesMemoryFit() {
        let physicalMemory: UInt64 = 16_000_000_000

        #expect(
            ModelCenterCatalogPolicy.memoryFit(
                weightBytes: 1_000_000_000,
                physicalMemoryBytes: physicalMemory,
                platform: .macOS
            ) == .likelyFits
        )
        #expect(
            ModelCenterCatalogPolicy.memoryFit(
                weightBytes: 5_000_000_000,
                physicalMemoryBytes: physicalMemory,
                platform: .macOS
            ) == .tight
        )
        #expect(
            ModelCenterCatalogPolicy.memoryFit(
                weightBytes: 7_000_000_000,
                physicalMemoryBytes: physicalMemory,
                platform: .macOS
            ) == .mayExceed
        )
        #expect(
            ModelCenterCatalogPolicy.memoryFit(
                weightBytes: nil,
                physicalMemoryBytes: physicalMemory,
                platform: .macOS
            ) == .unknown
        )
        // An app gets a smaller share of the memory on iPhone and iPad.
        #expect(
            ModelCenterCatalogPolicy.memoryFit(
                weightBytes: 5_000_000_000,
                physicalMemoryBytes: physicalMemory,
                platform: .iOS
            ) == .mayExceed
        )
    }

    @Test("uses a more conservative memory budget and search size for iOS devices")
    func adaptsModelRecommendationsToPlatform() {
        let physicalMemory: UInt64 = 32_000_000_000
        let iosWeightLimit = ModelSetupAdvisor.conservativeWeightLimitBytes(
            physicalMemoryBytes: physicalMemory,
            platform: .iOS
        )
        let macOSWeightLimit = ModelSetupAdvisor.conservativeWeightLimitBytes(
            physicalMemoryBytes: physicalMemory,
            platform: .macOS
        )

        #expect(iosWeightLimit != nil)
        #expect(macOSWeightLimit != nil)
        if let iosWeightLimit, let macOSWeightLimit {
            #expect(iosWeightLimit < macOSWeightLimit)
        }
        #expect(
            ModelSetupAdvisor.searchQuery(
                for: .coding,
                physicalMemoryBytes: physicalMemory,
                platform: .macOS
            ) == "7B coder"
        )
        #expect(
            ModelSetupAdvisor.searchQuery(
                for: .coding,
                physicalMemoryBytes: physicalMemory,
                platform: .iOS
            ) == "3B coder"
        )
        #expect(
            ModelCenterCatalogPolicy.memoryFit(
                weightBytes: 4_000_000_000,
                physicalMemoryBytes: 16_000_000_000,
                platform: .macOS
            ) == .likelyFits
        )
        #expect(
            ModelCenterCatalogPolicy.memoryFit(
                weightBytes: 4_000_000_000,
                physicalMemoryBytes: 16_000_000_000,
                platform: .iOS
            ) == .tight
        )

        let macOSContext = ModelSetupAdvisor.estimatedUsableContextTokens(
            maximumContextTokens: 131_072,
            weightBytes: 4_000_000_000,
            kvCacheBytesPerToken: 65_536,
            physicalMemoryBytes: 16_000_000_000,
            platform: .macOS
        )
        let iOSContext = ModelSetupAdvisor.estimatedUsableContextTokens(
            maximumContextTokens: 131_072,
            weightBytes: 4_000_000_000,
            kvCacheBytesPerToken: 65_536,
            physicalMemoryBytes: 16_000_000_000,
            platform: .iOS
        )

        #expect(macOSContext != nil)
        #expect(iOSContext != nil)
        if let macOSContext, let iOSContext {
            #expect(iOSContext < macOSContext)
        }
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

    @Test("curated catalog filters use explicit capabilities rather than broad family names")
    func curatedFiltersAvoidFamilyFalsePositives() {
        #expect(
            ModelCenterCatalogPolicy.isCodingModel(
                repositoryID: "mlx-community/Qwen3-8B-4bit",
                tags: ["mlx", "text-generation"]
            ) == false
        )
        #expect(
            ModelCenterCatalogPolicy.isCodingModel(
                repositoryID: "mlx-community/Qwen3-Coder-8B-4bit",
                tags: []
            )
        )
        #expect(
            ModelCenterCatalogPolicy.isCodingModel(
                repositoryID: "mlx-community/General-8B",
                tags: ["code-generation"]
            )
        )
        #expect(
            ModelCenterCatalogPolicy.isReasoningModel(
                repositoryID: "mlx-community/DeepSeek-V3-8B-4bit",
                tags: []
            ) == false
        )
        #expect(
            ModelCenterCatalogPolicy.isReasoningModel(
                repositoryID: "mlx-community/DeepSeek-R1-Distill-8B",
                tags: []
            )
        )
        #expect(
            ModelCenterCatalogPolicy.isReasoningModel(
                repositoryID: "mlx-community/General-8B",
                tags: ["reasoning"]
            )
        )
        #expect(
            ModelCenterCatalogPolicy.isLightweightModel(
                parameterCount: 3_000_000_000,
                weightBytes: 4_500_000_000
            )
        )
        #expect(
            ModelCenterCatalogPolicy.isLightweightModel(
                parameterCount: 8_000_000_000,
                weightBytes: 2_000_000_000
            ) == false
        )
        #expect(
            ModelCenterCatalogPolicy.isLightweightModel(parameterCount: nil, weightBytes: nil) == false
        )
    }

    @Test("sanitizes catalog metadata and preserves it when file sizes are hydrated")
    func catalogMetadataSurvivesHydration() {
        let tags = ModelCenterCatalogPolicy.catalogTags(from: [
            "mlx",
            "safetensors",
            "chat",
            "chat",
            "instruction-tuned",
            "invalid\nvalue",
        ])
        #expect(tags == ["chat", "instruction-tuned"])
        #expect(ModelCenterCatalogPolicy.safeMetadataLabel("text-generation") == "text-generation")
        #expect(ModelCenterCatalogPolicy.safeMetadataLabel("invalid\nvalue") == nil)

        let entry = ModelCatalogEntry(
            id: "mlx-community/Qwen3-Coder-4B-4bit",
            kind: .text,
            author: "mlx-community",
            revision: "0123456789abcdef",
            downloadFiles: ["config.json", "model.safetensors", "tokenizer.json"],
            selectedFileSizes: ["config.json": 512],
            estimatedSizeBytes: nil,
            estimatedWeightBytes: nil,
            maximumContextTokens: 32_768,
            estimatedKVCacheBytesPerToken: nil,
            downloads: 100,
            likes: 10,
            pipelineTag: "text-generation",
            architecture: "Qwen3ForCausalLM",
            languages: ["en"],
            baseModels: ["Qwen/Qwen3-4B"],
            tags: tags
        )
        let hydrated = entry.withHydratedMetadata(
            estimatedSizeBytes: 2_000_000_000,
            estimatedWeightBytes: 1_900_000_000,
            parameterCount: 4_000_000_000,
            license: "Apache 2.0"
        )

        #expect(hydrated.pipelineTag == "text-generation")
        #expect(hydrated.architecture == "Qwen3ForCausalLM")
        #expect(hydrated.languages == ["en"])
        #expect(hydrated.baseModels == ["Qwen/Qwen3-4B"])
        #expect(hydrated.tags == tags)
        #expect(hydrated.selectedFileSizes == ["config.json": 512])
    }

    @Test("formats parameter counts and estimates required RAM from weights")
    func formatsParametersAndEstimatesRAM() {
        #expect(ModelCenterCatalogPolicy.formattedParameterCount(7_996_156_490) == "8B")
        #expect(ModelCenterCatalogPolicy.formattedParameterCount(1_520_000_000) == "1.5B")
        #expect(ModelCenterCatalogPolicy.formattedParameterCount(500_000_000) == "500M")
        #expect(ModelCenterCatalogPolicy.estimatedRequiredRAMBytes(weightBytes: 4_000_000_000) == 6_000_000_000)
        #expect(ModelCenterCatalogPolicy.estimatedRequiredRAMBytes(weightBytes: nil) == nil)
    }

    @Test("tracks monotonic byte-weighted download progress and explicit post-transfer verification/installation stages")
    func downloadProgressStateMachineAndRateCalculation() throws {
        let start = Date(timeIntervalSince1970: 1_000)

        // 1. Byte mode: monotonic progress, rate & ETA, true transferred fraction up to 1.0,
        // and explicit indeterminate verifying/finalizing stages before completion.
        var byteTracker = ModelDownloadProgressTracker(expectedTotalBytes: 1_000_000, totalFiles: 2, now: start)
        let prep = byteTracker.transition(to: .preparing, now: start)
        #expect(prep.stage == .preparing)
        #expect(prep.displayFraction == nil)

        let p1 = byteTracker.update(completedUnitCount: 250_000, totalUnitCount: 1_000_000, sdkFractionCompleted: 0.25, now: start.addingTimeInterval(1))
        #expect(p1.stage == .downloading)
        #expect(p1.completedBytes == 250_000)
        #expect(p1.displayFraction == 0.25)

        // Fluctuating lower child report must not cause backward regression
        let pRegression = byteTracker.update(completedUnitCount: 180_000, totalUnitCount: 1_000_000, sdkFractionCompleted: 0.18, now: start.addingTimeInterval(1.2))
        #expect(pRegression.completedBytes == 250_000)

        let p2 = byteTracker.update(completedUnitCount: 750_000, totalUnitCount: 1_000_000, sdkFractionCompleted: 0.75, now: start.addingTimeInterval(2))
        #expect(p2.completedBytes == 750_000)
        let rate = try #require(p2.transferRateBytesPerSecond)
        #expect(abs(rate - 500_000) < 1_000)
        let eta = try #require(p2.estimatedRemainingTime)
        #expect(abs(eta - 0.5) < 0.05)

        // Downloading reflects real transferred bytes; verifying/finalizing are explicit indeterminate stages
        let pFullBytes = byteTracker.update(completedUnitCount: 1_000_000, totalUnitCount: 1_000_000, sdkFractionCompleted: 1.0, now: start.addingTimeInterval(2.5))
        #expect(pFullBytes.displayFraction == 1.0)
        let verifying = byteTracker.transition(to: .verifying, now: start.addingTimeInterval(2.6))
        #expect(verifying.stage == .verifying)
        #expect(verifying.displayFraction == nil)
        let finalizing = byteTracker.transition(to: .finalizing, now: start.addingTimeInterval(2.7))
        #expect(finalizing.stage == .finalizing)
        #expect(finalizing.displayFraction == nil)
        #expect(byteTracker.transition(to: .completed, now: start.addingTimeInterval(3.0)).displayFraction == 1.0)

        // 2. File-count mode: SDK reports 2 / 8 files for a 4 GB model -> never treats totalBytes as 8 bytes
        var fileTracker = ModelDownloadProgressTracker(expectedTotalBytes: 4_000_000_000, totalFiles: 8, now: start)
        let fileUpdate = fileTracker.update(completedUnitCount: 2, totalUnitCount: 8, sdkFractionCompleted: 0.25, currentFileName: "model-00001.safetensors", now: start.addingTimeInterval(1))
        #expect(fileUpdate.totalBytes == 4_000_000_000)
        #expect(fileUpdate.completedBytes == 1_000_000_000)
        #expect(fileUpdate.completedFiles == 2)
        #expect(fileUpdate.totalFiles == 8)
        #expect(fileUpdate.currentFileName == "model-00001.safetensors")

        // 3. Indeterminate when total size is genuinely unknown
        var unknownTracker = ModelDownloadProgressTracker(expectedTotalBytes: nil, totalFiles: 0, now: start)
        let unknownProgress = unknownTracker.update(completedUnitCount: 0, totalUnitCount: 0, sdkFractionCompleted: nil, now: start.addingTimeInterval(1))
        #expect(unknownProgress.isIndeterminate)
        #expect(unknownProgress.fractionCompleted == nil)
        #expect(unknownProgress.displayFraction == nil)
    }

    @Test("formats fractional early progress accurately without 0% rounding and strips raw byte strings")
    func formatsEarlyProgressAndSanitizesRawCounters() throws {
        // Reproduces real Qwen3-8B-4bit observation: 15,947,370 / 4,623,782,544 (~0.345%)
        let early = ModelCenterDownloadProgress(
            completedBytes: 15_947_370,
            totalBytes: 4_623_782_544,
            transferRateBytesPerSecond: nil,
            secondsSinceLastByteUpdate: 0.2,
            secondsSinceTransferStarted: 0.4,
            stage: .downloading
        )
        let enLocale = Locale(identifier: "en_US")
        #expect(early.formattedPercentage(locale: enLocale) == "0.3%")
        #expect(early.isCalculatingSpeed)
        #expect(early.formattedSpeed(locale: enLocale) == nil)
        #expect(early.formattedETA(locale: enLocale) == nil)

        // Sub-0.05% once bytes have started flowing still shows >= 0.1%, never 0%.
        let tinyProgress = ModelCenterDownloadProgress(
            completedBytes: 1_000_000,
            totalBytes: 4_623_782_544,
            stage: .downloading
        )
        #expect(tinyProgress.formattedPercentage(locale: enLocale) == "0.1%")

        // Mid-flight 42% with rate & ETA
        let active = ModelCenterDownloadProgress(
            completedBytes: 1_942_000_000,
            totalBytes: 4_623_782_544,
            transferRateBytesPerSecond: 48_200_000,
            secondsSinceLastByteUpdate: 0.1,
            secondsSinceTransferStarted: 40,
            stage: .downloading
        )
        #expect(active.formattedPercentage(locale: enLocale) == "42%")
        #expect(!active.isCalculatingSpeed)
        #expect(active.formattedSpeed(locale: enLocale) != nil)
        #expect(active.formattedETA(locale: enLocale) != nil)

        // Raw SDK byte counters must never leak into currentFileName
        #expect(ModelDownloadProgressTracker.sanitizeCurrentFileName("Downloading 15947370 of 4623782544") == nil)
        #expect(ModelDownloadProgressTracker.sanitizeCurrentFileName("15947370 of 4623782544") == nil)
        #expect(
            ModelDownloadProgressTracker.sanitizeCurrentFileName("model-00001-of-00003.safetensors")
                == "model-00001-of-00003.safetensors"
        )
        #expect(ModelDownloadProgressTracker.sanitizeCurrentFileName("weights/config.json") == "config.json")
    }

    @Test("matches quantization filter categories accurately across naming conventions")
    func matchesQuantizationFilterCategoriesAccurately() {
        typealias Category = ModelCenterCatalogPolicy.ModelQuantizationCategory

        #expect(Category.all.matches(repositoryID: "mlx-community/Qwen3-8B"))

        #expect(Category.bit4.matches(repositoryID: "mlx-community/Qwen3-4B-4bit"))
        #expect(Category.bit4.matches(repositoryID: "mlx-community/Model-INT4"))
        #expect(Category.bit4.matches(repositoryID: "mlx-community/Model-MXFP4"))
        #expect(!Category.bit4.matches(repositoryID: "mlx-community/Qwen3-8B-8bit"))
        #expect(!Category.bit4.matches(repositoryID: "mlx-community/Qwen3-8B"))

        #expect(Category.bit8.matches(repositoryID: "mlx-community/Qwen3-8B-8bit"))
        #expect(Category.bit8.matches(repositoryID: "mlx-community/Model-FP8"))
        #expect(Category.bit8.matches(repositoryID: "mlx-community/Model-INT8"))
        #expect(!Category.bit8.matches(repositoryID: "mlx-community/Qwen3-8B-4bit"))

        #expect(Category.compact.matches(repositoryID: "mlx-community/Model-2bit"))
        #expect(Category.compact.matches(repositoryID: "mlx-community/Model-3-bit"))
        #expect(Category.compact.matches(repositoryID: "mlx-community/Model-6bit"))
        #expect(!Category.compact.matches(repositoryID: "mlx-community/Model-4bit"))

        #expect(Category.float16.matches(repositoryID: "mlx-community/Model-bf16"))
        #expect(Category.float16.matches(repositoryID: "mlx-community/Model-FP16"))
        #expect(!Category.float16.matches(repositoryID: "mlx-community/Model-8bit"))
    }

    @Test("formats repository file summaries truthfully without fabricating weight formats")
    func formatsCatalogFileSummaryTruthfully() {
        let emptySummary = ModelCenterCatalogPolicy.fileFormatSummary(for: [])
        #expect(emptySummary == localizedString("Pending file list"))

        let safetensorsSummary = ModelCenterCatalogPolicy.fileFormatSummary(
            for: [
                "config.json",
                "model-00001-of-00002.safetensors",
                "model-00002-of-00002.safetensors",
                "tokenizer.json",
            ]
        )
        #expect(safetensorsSummary.contains("Safetensors (2)"))
        #expect(safetensorsSummary.contains(localizedString("Config")))
        #expect(safetensorsSummary.contains(localizedString("Tokenizer")))

        let npzSummary = ModelCenterCatalogPolicy.fileFormatSummary(for: ["weights.npz", "config.json"])
        #expect(npzSummary.contains("NPZ"))
        #expect(!npzSummary.contains("Safetensors"))

        let unknownSummary = ModelCenterCatalogPolicy.fileFormatSummary(for: ["README.md", "notes.txt"])
        #expect(!unknownSummary.contains("Safetensors"))
        #expect(unknownSummary.contains("2"))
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
