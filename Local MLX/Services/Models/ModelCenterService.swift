import Foundation
import HuggingFace
import MLXLLM
import MLXLMCommon
import MLXVLM
import Observation

@MainActor
private final class ModelCenterDownloadRateSampler {
    private var tracker: ModelDownloadProgressTracker
    private var lastEmittedAt: Date?
    private var lastProgress: Progress?
    private var currentStage: ModelDownloadStage = .preparing

    init(expectedTotalBytes: Int64?, totalFiles: Int) {
        self.tracker = ModelDownloadProgressTracker(
            expectedTotalBytes: expectedTotalBytes,
            totalFiles: totalFiles
        )
    }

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
        lastProgress = progress
        currentStage = .downloading
        let sanitizedFileName = ModelDownloadProgressTracker.sanitizeCurrentFileName(progress.localizedAdditionalDescription)
            ?? ModelDownloadProgressTracker.sanitizeCurrentFileName(progress.localizedDescription)
        return tracker.update(
            completedUnitCount: progress.completedUnitCount,
            totalUnitCount: progress.totalUnitCount,
            sdkFractionCompleted: progress.fractionCompleted,
            currentFileName: sanitizedFileName,
            now: now
        )
    }

    func heartbeat(now: Date = .now) -> ModelCenterDownloadProgress? {
        if let lastEmittedAt, now.timeIntervalSince(lastEmittedAt) < 0.95 {
            return nil
        }
        lastEmittedAt = now
        if let lastProgress {
            return snapshot(from: lastProgress, now: now)
        }
        return tracker.transition(to: currentStage, now: now)
    }

    func transition(to stage: ModelDownloadStage, currentFileName: String? = nil, now: Date = .now) -> ModelCenterDownloadProgress {
        currentStage = stage
        return tracker.transition(to: stage, currentFileName: currentFileName, now: now)
    }
}

actor ModelCenterService {
    private struct CachedModelMetadata: Sendable {
        let estimatedSizeBytes: Int64?
        let estimatedWeightBytes: Int64?
        let parameterCount: Int64?
        let license: String?
        let selectedFileSizes: [String: Int64]
        let maximumContextTokens: Int?
        let kvCacheBytesPerToken: Int64?
        let mixtureOfExperts: MixtureOfExperts?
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
                if let cached = metadataCache["\(entry.id)@\(entry.revision)"] {
                    entries.append(entry.withHydratedMetadata(
                        estimatedSizeBytes: cached.estimatedSizeBytes,
                        estimatedWeightBytes: cached.estimatedWeightBytes,
                        parameterCount: cached.parameterCount,
                        license: cached.license,
                        cachedPartialBytes: entry.cachedPartialBytes,
                        selectedFileSizes: cached.selectedFileSizes,
                        maximumContextTokens: cached.maximumContextTokens,
                        estimatedKVCacheBytesPerToken: cached.kvCacheBytesPerToken,
                        mixtureOfExperts: cached.mixtureOfExperts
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
                cachedPartialBytes: partialBytes,
                selectedFileSizes: cached.selectedFileSizes,
                maximumContextTokens: cached.maximumContextTokens,
                estimatedKVCacheBytesPerToken: cached.kvCacheBytesPerToken,
                mixtureOfExperts: cached.mixtureOfExperts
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

            // The list only carries a few configuration fields; the file has the context sizes.
            let configuration = await contextConfiguration(repositoryID: entry.id, revision: entry.revision)
            let maximumContext = configuration.flatMap(ModelCenterCatalogPolicy.maximumContextTokens)
            let kvBytes = configuration.flatMap(ModelCenterCatalogPolicy.kvCacheBytesPerToken)
            let experts = configuration.flatMap(MixtureOfExperts.init(configuration:))

            metadataCache[cacheKey] = CachedModelMetadata(
                estimatedSizeBytes: totalBytes,
                estimatedWeightBytes: weightBytes,
                parameterCount: parameterCount,
                license: license,
                selectedFileSizes: sizeEstimate.fileSizes,
                maximumContextTokens: maximumContext,
                kvCacheBytesPerToken: kvBytes,
                mixtureOfExperts: experts
            )
            return entry.withHydratedMetadata(
                estimatedSizeBytes: totalBytes,
                estimatedWeightBytes: weightBytes,
                parameterCount: parameterCount,
                license: license,
                cachedPartialBytes: partialBytes,
                selectedFileSizes: sizeEstimate.fileSizes,
                maximumContextTokens: maximumContext,
                estimatedKVCacheBytesPerToken: kvBytes,
                mixtureOfExperts: experts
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

    private func contextConfiguration(repositoryID: String, revision: String) async -> [String: Any]? {
        guard ModelCenterCatalogPolicy.isSafeRepositoryID(repositoryID),
              !revision.contains("/"), !revision.contains(".."),
              let url = URL(string: "https://huggingface.co/\(repositoryID)/resolve/")?
                .appending(path: revision)
                .appending(path: "config.json"),
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              data.count <= 200_000,
              let configuration = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return ModelCenterCatalogPolicy.contextConfiguration(from: configuration)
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

        let rateSampler = await MainActor.run {
            ModelCenterDownloadRateSampler(
                expectedTotalBytes: model.estimatedSizeBytes,
                totalFiles: files.count
            )
        }
        await MainActor.run {
            progressHandler(rateSampler.transition(to: .preparing))
            progressHandler(rateSampler.transition(to: .resolvingFiles))
        }

        let heartbeatTask = Task { @MainActor in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                if let update = rateSampler.heartbeat() {
                    progressHandler(update)
                }
            }
        }
        defer { heartbeatTask.cancel() }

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
            heartbeatTask.cancel()
            try Task.checkCancellation()
            await MainActor.run {
                progressHandler(rateSampler.transition(to: .verifying))
            }
            let configPath = stagingURL.appendingPathComponent("config.json").path
            guard FileManager.default.fileExists(atPath: configPath) else {
                throw ModelCenterError.incompleteSnapshot
            }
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
        guard isRegistered,
              !ModelCenterCatalogPolicy.isAuxiliaryModel(repositoryID: repositoryID, tags: model.tags ?? [])
        else { return nil }
        let tokenizerConfiguration = configuration["tokenizer_config"] as? [String: Any]
        // Unknown counts as present: only a tokenizer block without a template marks a base model.
        let hasChatTemplate = tokenizerConfiguration.map { $0["chat_template"] != nil } ?? true
            || fileNames.contains { $0.hasPrefix("chat_template.") }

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
        let architectures = configuration["architectures"] as? [String] ?? []
        let architecture = ModelCenterCatalogPolicy.safeMetadataLabel(architectures.first)
            ?? ModelCenterCatalogPolicy.safeMetadataLabel(modelType)

        return ModelCatalogEntry(
            id: repositoryID,
            kind: kind,
            author: model.author,
            revision: model.sha ?? "main",
            downloadFiles: downloadFiles,
            selectedFileSizes: sizeEstimate.fileSizes,
            estimatedSizeBytes: totalBytes,
            estimatedWeightBytes: weightBytes,
            parameterCount: parameterCount,
            license: ModelCenterCatalogPolicy.license(fromCardData: model.cardData, tags: model.tags),
            cachedPartialBytes: partialCacheBytes(forRepositoryID: repositoryID),
            maximumContextTokens: ModelCenterCatalogPolicy.maximumContextTokens(from: contextConfiguration),
            estimatedKVCacheBytesPerToken: ModelCenterCatalogPolicy.kvCacheBytesPerToken(from: contextConfiguration),
            downloads: model.downloads,
            likes: model.likes,
            pipelineTag: ModelCenterCatalogPolicy.safeMetadataLabel(model.pipelineTag),
            architecture: architecture,
            languages: ModelCenterCatalogPolicy.languages(fromCardData: model.cardData, tags: model.tags),
            baseModels: ModelCenterCatalogPolicy.baseModels(fromCardData: model.cardData, tags: model.tags),
            tags: ModelCenterCatalogPolicy.catalogTags(from: model.tags),
            lastModified: model.lastModified,
            quantizationBits: ModelCenterCatalogPolicy.quantizationBits(from: configuration),
            hasChatTemplate: hasChatTemplate,
            mixtureOfExperts: MixtureOfExperts(configuration: contextConfiguration)
        )
    }
}

private enum ModelCenterError: LocalizedError {
    case invalidCatalogEntry
    case incompleteSnapshot

    var errorDescription: String? {
        switch self {
        case .invalidCatalogEntry:
            localizedString("This Hugging Face entry contains an invalid repository ID or unsupported file set.")
        case .incompleteSnapshot:
            localizedString("The downloaded model snapshot is incomplete and cannot be installed.")
        }
    }
}
