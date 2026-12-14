import Foundation
import HuggingFace
import MLXLLM
import MLXLMCommon
import MLXVLM
import Observation

@MainActor
private final class ModelCenterDownloadRateSampler {
    private struct Sample {
        let date: Date
        let completedBytes: Int64
    }

    private var samples: [Sample] = []
    private var lastCompletedBytes: Int64?
    private var lastByteUpdateDate: Date?
    private var lastEmittedAt: Date?
    private var transferStartedAt = Date.now

    func shouldEmit(for progress: Progress, now: Date = .now) -> Bool {
        let completed = max(progress.completedUnitCount, 0)
        let total = max(progress.totalUnitCount, 0)
        if total > 0 && completed >= total {
            lastEmittedAt = now
            return true
        }
        guard let lastEmittedAt else {
            self.lastEmittedAt = now
            return true
        }
        if now.timeIntervalSince(lastEmittedAt) >= 0.08 {
            self.lastEmittedAt = now
            return true
        }
        return false
    }

    func snapshot(from progress: Progress, now: Date = .now) -> ModelCenterDownloadProgress {
        let completedBytes = max(progress.completedUnitCount, 0)

        if let lastCompletedBytes, completedBytes < lastCompletedBytes {
            // A validated retry can restart an individual file's byte count.
            // Drop old rate samples rather than reporting a negative or stale rate.
            samples.removeAll(keepingCapacity: true)
            lastByteUpdateDate = nil
            transferStartedAt = now
        }

        if completedBytes > (lastCompletedBytes ?? 0) {
            if let lastSample = samples.last,
               now.timeIntervalSince(lastSample.date) > 5 {
                samples.removeAll(keepingCapacity: true)
            }
            samples.append(Sample(date: now, completedBytes: completedBytes))
            lastByteUpdateDate = now
            let windowStart = now.addingTimeInterval(-5)
            while samples.count > 1, samples[1].date < windowStart {
                samples.removeFirst()
            }
        }
        lastCompletedBytes = completedBytes

        let transferRate: Double?
        if let first = samples.first,
           let last = samples.last,
           first.date < last.date,
           let lastByteUpdateDate,
           now.timeIntervalSince(lastByteUpdateDate) <= 2 {
            let elapsed = last.date.timeIntervalSince(first.date)
            let transferred = last.completedBytes - first.completedBytes
            transferRate = elapsed > 0 && transferred > 0
                ? Double(transferred) / elapsed
                : nil
        } else {
            transferRate = nil
        }

        let secondsSinceLastByteUpdate = lastByteUpdateDate.map {
            max(now.timeIntervalSince($0), 0)
        }

        return ModelCenterDownloadProgress(
            completedBytes: completedBytes,
            totalBytes: max(progress.totalUnitCount, 0),
            transferRateBytesPerSecond: transferRate,
            secondsSinceLastByteUpdate: secondsSinceLastByteUpdate,
            secondsSinceTransferStarted: max(now.timeIntervalSince(transferStartedAt), 0)
        )
    }
}

actor ModelCenterService {
    private struct CachedModelMetadata: Sendable {
        let estimatedSizeBytes: Int64?
        let estimatedWeightBytes: Int64?
        let parameterCount: Int64?
        let license: String?
    }

    private let client = HubClient()
    private var metadataCache: [String: CachedModelMetadata] = [:]

    func searchModels(
        query: String,
        kind: LocalModelKind = .text,
        author: String? = nil,
        limit: Int = 60
    ) async throws -> (entries: [ModelCatalogEntry], hasMore: Bool) {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAuthor = author?.trimmingCharacters(in: .whitespacesAndNewlines)
        let clampedLimit = min(max(limit, 20), 240)
        let response = try await client.listModels(
            search: trimmedQuery.isEmpty ? nil : trimmedQuery,
            author: (trimmedAuthor?.isEmpty == false) ? trimmedAuthor : nil,
            filter: "mlx",
            sort: "downloads",
            direction: .descending,
            limit: clampedLimit,
            full: true,
            gated: false,
            pipelineTag: kind == .text ? "text-generation" : nil,
            fetchConfig: true
        )

        var entries: [ModelCatalogEntry] = []
        entries.reserveCapacity(response.items.count)
        for model in response.items {
            try Task.checkCancellation()
            if let entry = await catalogEntry(for: model, kind: kind) {
                let partialBytes = partialCacheBytes(forRepositoryID: entry.id)
                if let cached = metadataCache["\(entry.id)@\(entry.revision)"] {
                    entries.append(entry.withHydratedMetadata(
                        estimatedSizeBytes: cached.estimatedSizeBytes,
                        estimatedWeightBytes: cached.estimatedWeightBytes,
                        parameterCount: cached.parameterCount,
                        license: cached.license,
                        cachedPartialBytes: partialBytes
                    ))
                } else if partialBytes > 0 {
                    entries.append(entry.withHydratedMetadata(
                        estimatedSizeBytes: nil,
                        estimatedWeightBytes: nil,
                        parameterCount: nil,
                        cachedPartialBytes: partialBytes
                    ))
                } else {
                    entries.append(entry)
                }
            }
        }
        let hasMore = response.items.count >= clampedLimit && clampedLimit < 240
        return (entries, hasMore)
    }

    /// Hydrates exact file sizes, safetensors weights, parameter counts, and license metadata
    /// from Hugging Face (`?blobs=true&cardData=true`) because listModels responses omit blob sizes.
    func hydrateMetadata(for entry: ModelCatalogEntry) async -> ModelCatalogEntry {
        let partialBytes = partialCacheBytes(forRepositoryID: entry.id)
        let cacheKey = "\(entry.id)@\(entry.revision)"
        if let cached = metadataCache[cacheKey] {
            return entry.withHydratedMetadata(
                estimatedSizeBytes: cached.estimatedSizeBytes,
                estimatedWeightBytes: cached.estimatedWeightBytes,
                parameterCount: cached.parameterCount,
                license: cached.license,
                cachedPartialBytes: partialBytes
            )
        }

        guard let repoID = Repo.ID(rawValue: entry.id) else {
            return entry
        }

        do {
            let model = try await client.getModel(
                repoID,
                revision: entry.revision,
                filesMetadata: true,
                cardData: true
            )
            let sizeEstimate = ModelCenterCatalogPolicy.estimateSizes(
                from: (model.siblings ?? []).map { sibling in
                    ModelFileSize(name: sibling.relativeFilename, sizeBytes: sibling.size.map(Int64.init))
                },
                selectedFiles: entry.downloadFiles
            )
            let totalBytes = sizeEstimate.totalBytes ?? model.usedStorage.map(Int64.init)
            let weightBytes = sizeEstimate.weightBytes ?? totalBytes
            let parameterCount = ModelCenterCatalogPolicy.extractParameterCount(from: model.safetensors)
            let license = ModelCenterCatalogPolicy.license(fromCardData: model.cardData, tags: model.tags)

            metadataCache[cacheKey] = CachedModelMetadata(
                estimatedSizeBytes: totalBytes,
                estimatedWeightBytes: weightBytes,
                parameterCount: parameterCount,
                license: license
            )
            return entry.withHydratedMetadata(
                estimatedSizeBytes: totalBytes,
                estimatedWeightBytes: weightBytes,
                parameterCount: parameterCount,
                license: license,
                cachedPartialBytes: partialBytes
            )
        } catch {
            return entry.withHydratedMetadata(
                estimatedSizeBytes: nil,
                estimatedWeightBytes: nil,
                parameterCount: nil,
                cachedPartialBytes: partialBytes
            )
        }
    }

    func partialCacheBytes(forRepositoryID repositoryID: String) -> Int64 {
        guard ModelCenterCatalogPolicy.isSafeRepositoryID(repositoryID),
              let repoID = Repo.ID(rawValue: repositoryID)
        else { return 0 }
        let blobsDir = (client.cache ?? .default).blobsDirectory(repo: repoID, kind: .model)
        return Self.directoryAllocatedSize(at: blobsDir)
    }

    func downloadSnapshot(
        for model: ModelCatalogEntry,
        progressHandler: @MainActor @Sendable @escaping (ModelCenterDownloadProgress) -> Void
    ) async throws -> URL {
        guard ModelCenterCatalogPolicy.isSafeRepositoryID(model.id),
              let repositoryID = Repo.ID(rawValue: model.id),
              let files = ModelCenterCatalogPolicy.downloadFiles(from: model.downloadFiles),
              files == model.downloadFiles
        else {
            throw ModelCenterError.invalidCatalogEntry
        }

        let stagingURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("Local-MLX-HF-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: stagingURL,
            withIntermediateDirectories: true
        )

        let rateSampler = await MainActor.run { ModelCenterDownloadRateSampler() }

        do {
            _ = try await client.downloadSnapshot(
                of: repositoryID,
                to: stagingURL,
                revision: model.revision,
                matching: files,
                maxConcurrentDownloads: 3,
                progressHandler: { progress in
                    let now = Date.now
                    guard rateSampler.shouldEmit(for: progress, now: now) else { return }
                    progressHandler(rateSampler.snapshot(from: progress, now: now))
                }
            )
            try Task.checkCancellation()
            return stagingURL
        } catch {
            try? FileManager.default.removeItem(at: stagingURL)
            throw error
        }
    }

    func removeStagingDirectory(at url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    /// Returns the Hugging Face Hub cache directory used for downloads.
    func huggingFaceCacheDirectory() -> URL? {
        client.cache?.cacheDirectory ?? HubCache.default.cacheDirectory
    }

    /// Measures disk usage inside the Hugging Face download cache without double-counting symlinks.
    func huggingFaceCacheSizeBytes() -> Int64 {
        guard let cacheDir = huggingFaceCacheDirectory() else { return 0 }
        return Self.directoryAllocatedSize(at: cacheDir)
    }

    /// Removes cached Hugging Face download artifacts without touching installed models in Application Support.
    func clearHuggingFaceCache() throws {
        guard let cacheDir = huggingFaceCacheDirectory() else { return }
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: cacheDir.path) else { return }
        let values = try cacheDir.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isDirectory == true, values.isSymbolicLink != true else { return }

        let children = try fileManager.contentsOfDirectory(
            at: cacheDir,
            includingPropertiesForKeys: nil,
            options: []
        )
        for child in children {
            try fileManager.removeItem(at: child)
        }
    }

    nonisolated static func directoryAllocatedSize(at directoryURL: URL) -> Int64 {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: directoryURL.path),
              let values = try? directoryURL.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
              values.isDirectory == true,
              values.isSymbolicLink != true,
              let enumerator = fileManager.enumerator(
                  at: directoryURL,
                  includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey],
                  options: []
              )
        else { return 0 }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let resourceValues = try? fileURL.resourceValues(
                forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey]
            ),
            resourceValues.isSymbolicLink != true,
            resourceValues.isRegularFile == true
            else { continue }

            total += Int64(resourceValues.totalFileAllocatedSize ?? resourceValues.fileSize ?? 0)
        }
        return total
    }

    private func catalogEntry(for model: HuggingFace.Model, kind: LocalModelKind) async -> ModelCatalogEntry? {
        let repositoryID = model.id.rawValue
        guard ModelCenterCatalogPolicy.isSafeRepositoryID(repositoryID),
              ModelCenterCatalogPolicy.isPublicRepository(model.visibility),
              model.isDisabled != true,
              model.gated == nil || model.gated == .notGated,
              model.library?.lowercased() == "mlx"
                || (model.tags ?? []).contains(where: { $0.caseInsensitiveCompare("mlx") == .orderedSame }),
              let siblings = model.siblings
        else {
            return nil
        }

        guard kind == .vision || model.pipelineTag == "text-generation" else { return nil }
        if kind == .text, ModelCenterCatalogPolicy.hasVisionOrAudioTags(model.tags ?? []) {
            return nil
        }

        let fileNames = siblings.map(\.relativeFilename)
        guard let downloadFiles = ModelCenterCatalogPolicy.downloadFiles(from: fileNames),
              let config = model.config,
              let configurationData = try? JSONEncoder().encode(config),
              let configuration = try? JSONSerialization.jsonObject(with: configurationData) as? [String: Any],
              let modelType = configuration["model_type"] as? String,
              !ModelCenterCatalogPolicy.isAudioConfiguration(configuration),
              ModelCenterCatalogPolicy.kind(from: configuration) == kind
        else {
            return nil
        }

        let isRegistered: Bool
        switch kind {
        case .text:
            isRegistered = await LLMTypeRegistry.shared.contains(modelType, configuration: configurationData)
        case .vision:
            isRegistered = await VLMTypeRegistry.shared.contains(modelType, configuration: configurationData)
        }
        guard isRegistered else { return nil }

        let sizeEstimate = ModelCenterCatalogPolicy.estimateSizes(
            from: siblings.map { sibling in
                ModelFileSize(name: sibling.relativeFilename, sizeBytes: sibling.size.map(Int64.init))
            },
            selectedFiles: downloadFiles
        )
        let contextConfiguration = ModelCenterCatalogPolicy.contextConfiguration(from: configuration)

        let totalBytes = sizeEstimate.totalBytes ?? model.usedStorage.map(Int64.init)
        let weightBytes = sizeEstimate.weightBytes ?? model.usedStorage.map(Int64.init)
        let parameterCount = ModelCenterCatalogPolicy.extractParameterCount(from: model.safetensors)

        return ModelCatalogEntry(
            id: repositoryID,
            kind: kind,
            author: model.author,
            revision: model.sha ?? "main",
            downloadFiles: downloadFiles,
            estimatedSizeBytes: totalBytes,
            estimatedWeightBytes: weightBytes,
            parameterCount: parameterCount,
            license: ModelCenterCatalogPolicy.license(fromCardData: model.cardData, tags: model.tags),
            cachedPartialBytes: partialCacheBytes(forRepositoryID: repositoryID),
            maximumContextTokens: ModelCenterCatalogPolicy.maximumContextTokens(from: contextConfiguration),
            estimatedKVCacheBytesPerToken: ModelCenterCatalogPolicy.kvCacheBytesPerToken(from: contextConfiguration),
            downloads: model.downloads,
            likes: model.likes
        )
    }
}

nonisolated enum ModelCenterCatalogPolicy {
    private static let metadataFiles: Set<String> = [
        "config.json",
        "generation_config.json",
        "tokenizer.json",
        "tokenizer.model",
        "tokenizer_config.json",
        "special_tokens_map.json",
        "preprocessor_config.json",
        "processor_config.json",
        "image_processor_config.json",
        "video_preprocessor_config.json",
        "added_tokens.json",
        "vocab.json",
        "merges.txt",
        "chat_template.json",
        "chat_template.jinja",
        "spiece.model",
    ]

    private static let visionOrAudioMarkers = [
        "vision",
        "visual",
        "image-to-text",
        "image-text-to-text",
        "visual-question-answering",
        "video-text-to-text",
        "multimodal",
        "multi-modal",
        "audio",
        "speech",
    ]

    static func downloadFiles(from names: [String]) -> [String]? {
        let selected = Set(names.filter { name in
            guard isSafeRootFilename(name) else { return false }
            return metadataFiles.contains(name)
                || name.hasSuffix(".safetensors")
                || name.hasSuffix(".safetensors.index.json")
        })

        let hasConfiguration = selected.contains("config.json")
        let hasWeights = selected.contains(where: { $0.hasSuffix(".safetensors") })
        let hasTokenizer = selected.contains("tokenizer.json")
            || selected.contains("tokenizer.model")
            || (selected.contains("vocab.json") && selected.contains("merges.txt"))

        guard hasConfiguration, hasWeights, hasTokenizer else { return nil }
        return selected.sorted()
    }

    static func isPublicRepository(_ visibility: Repo.Visibility?) -> Bool {
        visibility?.isPublic == true
    }

    static func estimateSizes(from files: [ModelFileSize], selectedFiles: [String]) -> ModelFileSizeEstimate {
        let selected = Set(selectedFiles)
        let includedFiles = files.filter { selected.contains($0.name) }
        let weights = includedFiles.filter { $0.name.hasSuffix(".safetensors") }

        func exactTotal(_ values: [ModelFileSize]) -> Int64? {
            guard !values.isEmpty, values.allSatisfy({ ($0.sizeBytes ?? -1) >= 0 }) else {
                return nil
            }
            return values.reduce(Int64.zero) { $0 + ($1.sizeBytes ?? 0) }
        }

        return ModelFileSizeEstimate(
            totalBytes: exactTotal(includedFiles),
            weightBytes: exactTotal(weights)
        )
    }

    static func estimatedRequiredRAMBytes(weightBytes: Int64?) -> Int64? {
        guard let weightBytes, weightBytes > 0 else { return nil }
        return Int64(Double(weightBytes) * 1.5)
    }

    static func quantizationLabel(for modelID: String) -> String? {
        let lowercased = modelID.lowercased()
        if let bitMatch = lowercased.firstMatch(of: /(?:^|[^a-z0-9])(2|3|4|5|6|8)-?bit(?:$|[^a-z0-9])/) {
            return "\(bitMatch.1)-bit"
        }
        if containsToken("mxfp4", in: lowercased) { return "MXFP4" }
        if containsToken("bf16", in: lowercased) { return "BF16" }
        if containsToken("fp16", in: lowercased) { return "FP16" }
        if containsToken("fp8", in: lowercased) { return "FP8" }
        if containsToken("int8", in: lowercased) { return "INT8" }
        if containsToken("int4", in: lowercased) { return "INT4" }
        return nil
    }

    private static func containsToken(_ token: String, in text: String) -> Bool {
        let escaped = NSRegularExpression.escapedPattern(for: token)
        guard let regex = try? Regex("(?:^|[^a-z0-9])\(escaped)(?:$|[^a-z0-9])") else {
            return text.contains(token)
        }
        return text.contains(regex)
    }

    static func formattedParameterCount(_ count: Int64) -> String {
        guard count > 0 else { return "—" }
        let billions = Double(count) / 1_000_000_000.0
        if billions >= 0.95 {
            let rounded = (billions * 10).rounded() / 10
            if abs(rounded.truncatingRemainder(dividingBy: 1)) < 0.05 || rounded >= 10 {
                return "\(Int(rounded.rounded()))B"
            }
            return String(format: "%.1fB", rounded)
        }
        let millions = max(1, Int((Double(count) / 1_000_000.0).rounded()))
        return "\(millions)M"
    }

    static func extractParameterCount(from safetensors: [String: Value]?) -> Int64? {
        guard let totalValue = safetensors?["total"] else { return nil }
        switch totalValue {
        case .int(let intVal):
            return intVal > 0 ? Int64(intVal) : nil
        case .double(let doubleVal):
            return doubleVal > 0 ? Int64(doubleVal) : nil
        case .string(let stringVal):
            if let parsed = Int64(stringVal), parsed > 0 { return parsed }
            return nil
        default:
            return nil
        }
    }

    static func memoryFit(weightBytes: Int64?, physicalMemoryBytes: UInt64) -> ModelMemoryFit {
        guard let weightBytes, weightBytes > 0, physicalMemoryBytes > 0 else { return .unknown }

        // The rough working-set multiplier leaves headroom for converted tensors and
        // some KV cache; actual use changes with the model, context, and other apps.
        let estimatedWorkingSet = Double(weightBytes) * 1.5
        let conservativeBudget = Double(physicalMemoryBytes) * 0.55
        if estimatedWorkingSet <= conservativeBudget * 0.70 { return .likelyFits }
        if estimatedWorkingSet <= conservativeBudget { return .tight }
        return .mayExceed
    }

    /// Returns the text-model configuration, preferring nested text settings where
    /// multimodal wrappers place their language-model dimensions.
    static func contextConfiguration(from configuration: [String: Any]) -> [String: Any] {
        guard let nestedTextConfiguration = configuration["text_config"] as? [String: Any] else {
            return configuration
        }
        return configuration.merging(nestedTextConfiguration) { _, nested in nested }
    }

    static func maximumContextTokens(from configuration: [String: Any]) -> Int? {
        integerValue(
            in: configuration,
            keys: ["max_position_embeddings", "max_seq_len", "max_sequence_length", "n_positions", "seq_length", "max_context_length"]
        )
    }

    /// Estimates the KV-cache cost per token using two-byte keys and values.
    /// Actual MLX cache formats and model implementations can differ.
    static func kvCacheBytesPerToken(from configuration: [String: Any]) -> Int64? {
        guard let layerCount = integerValue(
            in: configuration,
            keys: ["num_hidden_layers", "n_layer", "num_layers", "n_layers"]
        ),
        let keyValueHeads = integerValue(
            in: configuration,
            keys: ["num_key_value_heads", "n_head_kv", "num_kv_heads"]
        ) ?? integerValue(
            in: configuration,
            keys: ["num_attention_heads", "n_head", "attention_heads"]
        ),
        let headDimension = integerValue(in: configuration, keys: ["head_dim", "head_size"])
            ?? inferredHeadDimension(from: configuration),
        layerCount > 0,
        keyValueHeads > 0,
        headDimension > 0
        else {
            return nil
        }

        let bytes = Double(layerCount) * Double(keyValueHeads) * Double(headDimension) * 4
        guard bytes.isFinite, bytes > 0, bytes <= Double(Int64.max) else { return nil }
        return Int64(bytes)
    }

    private static func inferredHeadDimension(from configuration: [String: Any]) -> Int? {
        guard let hiddenSize = integerValue(in: configuration, keys: ["hidden_size", "n_embd", "d_model", "dim"]),
              let attentionHeads = integerValue(in: configuration, keys: ["num_attention_heads", "n_head", "attention_heads"]),
              hiddenSize > 0,
              attentionHeads > 0,
              hiddenSize.isMultiple(of: attentionHeads)
        else {
            return nil
        }
        return hiddenSize / attentionHeads
    }

    private static func integerValue(in configuration: [String: Any], keys: [String]) -> Int? {
        for key in keys {
            guard let number = configuration[key] as? NSNumber else { continue }
            let value = number.intValue
            if value > 0 { return value }
        }
        return nil
    }

    static func isSafeRepositoryID(_ id: String) -> Bool {
        let components = id.split(separator: "/", omittingEmptySubsequences: false)
        guard components.count == 2 else { return false }
        return components.allSatisfy { component in
            guard !component.isEmpty, component != ".", component != ".." else { return false }
            return component.unicodeScalars.allSatisfy { scalar in
                CharacterSet.alphanumerics.contains(scalar)
                    || scalar == "-"
                    || scalar == "_"
                    || scalar == "."
            }
        }
    }

    static func hasVisionOrAudioTags(_ tags: [String]) -> Bool {
        tags.contains { tag in
            let normalized = tag.lowercased()
            return visionOrAudioMarkers.contains(where: normalized.contains)
        }
    }

    static func isAudioConfiguration(_ configuration: [String: Any]) -> Bool {
        ["audio_config", "audio_tower", "speech_config", "audio_token_id"]
            .contains(where: { configuration[$0] != nil })
    }

    static func kind(from configuration: [String: Any]) -> LocalModelKind {
        let visionKeys = [
            "vision_config", "vision_tower", "visual", "mm_vision_tower",
            "vision_token_index", "image_token_index", "image_token_id",
            "video_token_index", "video_token_id", "cross_attention_layers",
        ]
        if visionKeys.contains(where: { configuration[$0] != nil }) {
            return .vision
        }

        let modelType = (configuration["model_type"] as? String ?? "").lowercased()
        let architectures = (configuration["architectures"] as? [String] ?? []).map { $0.lowercased() }
        let explicitVisionMarkers = ["llava", "mllama", "vision", "image", "vlm", "_vl", "-vl"]
        let isVision = ([modelType] + architectures).contains { identifier in
            if explicitVisionMarkers.contains(where: identifier.contains) {
                return true
            }
            if (identifier.contains("gemma3") || identifier.contains("gemma4")),
               !identifier.contains("text"),
               !identifier.contains("causallm") {
                return true
            }
            return false
        }
        return isVision ? .vision : .text
    }

    static func estimatedContextTokens(
        for model: ModelCatalogEntry,
        physicalMemoryBytes: UInt64 = ProcessInfo.processInfo.physicalMemory
    ) -> Int? {
        ModelSetupAdvisor.estimatedUsableContextTokens(
            maximumContextTokens: model.maximumContextTokens,
            weightBytes: model.estimatedWeightBytes,
            kvCacheBytesPerToken: model.estimatedKVCacheBytesPerToken,
            physicalMemoryBytes: physicalMemoryBytes
        )
    }

    static func isVisionOrAudioConfiguration(_ configuration: [String: Any]) -> Bool {
        let unsupportedKeys = [
            "vision_config",
            "vision_tower",
            "visual",
            "mm_vision_tower",
            "vision_token_index",
            "image_token_index",
            "image_token_id",
            "video_token_index",
            "video_token_id",
            "cross_attention_layers",
            "audio_config",
            "audio_tower",
            "speech_config",
        ]
        return unsupportedKeys.contains(where: { configuration[$0] != nil })
    }

    static func license(fromCardData cardData: [String: Value]?, tags: [String]?) -> String? {
        if let rawLicense = cardData?["license"] {
            switch rawLicense {
            case .string(let value):
                if let formatted = formattedLicense(from: value) {
                    return formatted
                }
            case .array(let values):
                for item in values {
                    if case .string(let value) = item, let formatted = formattedLicense(from: value) {
                        return formatted
                    }
                }
            default:
                break
            }
        }
        for tag in tags ?? [] where tag.lowercased().hasPrefix("license:") {
            let raw = String(tag.dropFirst("license:".count))
            if let formatted = formattedLicense(from: raw) {
                return formatted
            }
        }
        return nil
    }

    static func formattedLicense(from raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        switch trimmed.lowercased() {
        case "apache-2.0", "apache2.0", "apache2": return "Apache 2.0"
        case "mit": return "MIT"
        case "bsd-3-clause": return "BSD-3"
        case "bsd-2-clause": return "BSD-2"
        case "gemma": return "Gemma"
        case "llama3", "llama3.1", "llama3.2", "llama3.3", "llama4":
            return trimmed.replacingOccurrences(of: "llama", with: "Llama ", options: .caseInsensitive)
        case "cc-by-4.0": return "CC-BY 4.0"
        case "cc-by-nc-4.0": return "CC-BY-NC 4.0"
        case "other": return nil
        default:
            return trimmed.count <= 24 ? trimmed.uppercased() : String(trimmed.prefix(24))
        }
    }

    private static func isSafeRootFilename(_ name: String) -> Bool {
        guard !name.isEmpty,
              !name.hasPrefix("."),
              !name.contains("/"),
              !name.contains("\\"),
              !name.contains("..")
        else {
            return false
        }

        return name.unicodeScalars.allSatisfy { scalar in
            CharacterSet.alphanumerics.contains(scalar)
                || scalar == "-"
                || scalar == "_"
                || scalar == "."
        }
    }
}

private enum ModelCenterError: LocalizedError {
    case invalidCatalogEntry

    var errorDescription: String? {
        switch self {
        case .invalidCatalogEntry:
            String(localized: "This Hugging Face entry contains an invalid repository ID or unsupported file set.")
        }
    }
}
