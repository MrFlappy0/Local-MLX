import Foundation
import Observation

@MainActor
@Observable
final class ModelCenterViewModel {
    private(set) var models: [ModelCatalogEntry] = []
    private(set) var isSearching = false
    private(set) var isLoadingMore = false
    private(set) var canLoadMore = false
    private(set) var isHydratingSizes = false
    private(set) var searchError: String?
    private(set) var downloadingModelID: String?
    private(set) var downloadStage: ModelDownloadStage?
    private(set) var isFinalizingDownload = false
    private(set) var downloadProgress: ModelCenterDownloadProgress?
    private(set) var downloadMessage: String?
    private(set) var wasLastDownloadCancelled = false
    private(set) var downloadError: String?
    /// Repository of the last successful download, until it is used or dismissed.
    private(set) var completedModelID: String?
    private(set) var isCheckingDownload = false
    private(set) var pendingConfirmation: ModelDownloadConfirmation?

    var searchText = ""
    var kind: LocalModelKind = .text
    var selectedOrganization = ""

    /// Previews must not reach the network.
    private(set) var isPreview = false
    private let service = ModelCenterService()
    private var currentLimit = ModelCenterCatalogPolicy.initialSearchLimit
    private var searchTask: Task<Void, Never>?
    private var hydrationTask: Task<Void, Never>?
    private var downloadTask: Task<Void, Never>?
    private var activeSearchID: UUID?
    private var failedDownloadModel: ModelCatalogEntry?

    var canRetryDownload: Bool {
        failedDownloadModel != nil && downloadTask == nil
    }

    var failedDownloadModelID: String? {
        downloadTask == nil ? failedDownloadModel?.id : nil
    }

    init(searchText: String = "", kind: LocalModelKind = .text) {
        self.searchText = searchText
        self.kind = kind
    }

    init(previewModels: [ModelCatalogEntry], searchText: String = "", kind: LocalModelKind = .text) {
        self.isPreview = true
        self.models = previewModels
        self.searchText = searchText
        self.kind = kind
    }

    func search() {
        guard downloadTask == nil, !isPreview else { return }
        searchTask?.cancel()
        hydrationTask?.cancel()
        hydrationTask = nil
        isHydratingSizes = false
        isLoadingMore = false
        canLoadMore = false
        currentLimit = ModelCenterCatalogPolicy.initialSearchLimit
        let requestID = UUID()
        activeSearchID = requestID
        isSearching = true
        searchError = nil
        models = []
        let query = searchText
        let requestedKind = kind
        let requestedAuthor = selectedOrganization
        let limit = currentLimit

        searchTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.activeSearchID == requestID {
                    self.isSearching = false
                }
            }

            do {
                try await Task.sleep(for: .milliseconds(300))
                let response = try await self.service.searchModels(
                    query: query,
                    kind: requestedKind,
                    author: requestedAuthor,
                    limit: limit
                )
                try Task.checkCancellation()
                guard self.activeSearchID == requestID else { return }
                self.models = response.entries
                self.canLoadMore = ModelCenterCatalogPolicy.shouldOfferNextPage(
                    hasMore: response.hasMore,
                    searchLimit: limit
                )
                self.startMetadataHydration(for: response.entries, requestID: requestID)
            } catch is CancellationError {
                return
            } catch {
                guard self.activeSearchID == requestID else { return }
                self.searchError = error.localizedDescription
            }
        }
    }

    func loadMore() {
        guard downloadTask == nil,
              !isSearching,
              !isLoadingMore,
              !isHydratingSizes,
              canLoadMore,
              let nextLimit = ModelCenterCatalogPolicy.nextSearchLimit(after: currentLimit)
        else { return }

        let previousLimit = currentLimit
        currentLimit = nextLimit
        let requestID = UUID()
        activeSearchID = requestID
        isLoadingMore = true
        searchError = nil
        let query = searchText
        let requestedKind = kind
        let requestedAuthor = selectedOrganization

        searchTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.activeSearchID == requestID {
                    self.isLoadingMore = false
                }
            }

            do {
                let response = try await self.service.searchModels(
                    query: query,
                    kind: requestedKind,
                    author: requestedAuthor,
                    limit: nextLimit
                )
                try Task.checkCancellation()
                guard self.activeSearchID == requestID else { return }
                let existingByID = Dictionary(self.models.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                let merged = response.entries.map { existingByID[$0.id] ?? $0 }
                self.models = merged
                self.canLoadMore = ModelCenterCatalogPolicy.shouldOfferNextPage(
                    hasMore: response.hasMore,
                    searchLimit: nextLimit
                )
                self.startMetadataHydration(for: merged, requestID: requestID)
            } catch is CancellationError {
                return
            } catch {
                guard self.activeSearchID == requestID else { return }
                self.currentLimit = previousLimit
                self.searchError = error.localizedDescription
            }
        }
    }

    private func startMetadataHydration(for entries: [ModelCatalogEntry], requestID: UUID) {
        let entriesNeedingHydration = entries.enumerated().filter { _, entry in
            entry.estimatedSizeBytes == nil || entry.estimatedWeightBytes == nil || entry.parameterCount == nil
                || entry.license == nil || entry.maximumContextTokens == nil
        }
        guard !entriesNeedingHydration.isEmpty else { return }

        isHydratingSizes = true
        let service = self.service

        hydrationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.activeSearchID == requestID {
                    self.isHydratingSizes = false
                }
            }

            await withTaskGroup(of: (Int, ModelCatalogEntry).self) { group in
                var iterator = entriesNeedingHydration.makeIterator()
                let maxConcurrent = 6

                for _ in 0..<maxConcurrent {
                    guard let next = iterator.next() else { break }
                    group.addTask {
                        let hydrated = await service.hydrateMetadata(for: next.element)
                        return (next.offset, hydrated)
                    }
                }

                for await (index, hydrated) in group {
                    if Task.isCancelled || self.activeSearchID != requestID {
                        group.cancelAll()
                        return
                    }
                    if self.models.indices.contains(index), self.models[index].id == hydrated.id {
                        self.models[index] = hydrated
                    }
                    if let next = iterator.next() {
                        group.addTask {
                            let nextHydrated = await service.hydrateMetadata(for: next.element)
                            return (next.offset, nextHydrated)
                        }
                    }
                }
            }
        }
    }

    /// Entry point for the interface: starts right away, or asks first when the
    /// model may not fit or the network is metered.
    func requestDownload(_ model: ModelCatalogEntry, into library: LocalModelLibrary) {
        guard downloadTask == nil, !isCheckingDownload else { return }
        isCheckingDownload = true
        pendingConfirmation = nil
        Task { @MainActor [weak self, service] in
            // The space check needs the size, which may not be hydrated yet.
            let model = model.estimatedSizeBytes == nil ? await service.hydrateMetadata(for: model) : model
            let warnings = await ModelDownloadPreflight.warnings(for: model)
            guard let self else { return }
            self.isCheckingDownload = false
            if warnings.isEmpty {
                self.download(model, into: library)
            } else {
                self.pendingConfirmation = ModelDownloadConfirmation(model: model, warnings: warnings)
            }
        }
    }

    /// Downloads one of the hand-picked builds without going through the catalog screen.
    func requestDownload(repositoryID: String, kind: LocalModelKind, into library: LocalModelLibrary) {
        let parts = repositoryID.split(separator: "/").map(String.init)
        guard downloadTask == nil, !isCheckingDownload, !isPreview, parts.count == 2 else { return }
        isCheckingDownload = true
        downloadError = nil
        Task { @MainActor [weak self, service] in
            let result: Result<ModelCatalogEntry?, any Error>
            do {
                let response = try await service.searchModels(query: parts[1], kind: kind, author: parts[0], limit: 20)
                result = .success(response.entries.first { $0.id == repositoryID })
            } catch {
                result = .failure(error)
            }
            guard let self else { return }
            self.isCheckingDownload = false
            switch result {
            case .success(let entry?):
                self.requestDownload(entry, into: library)
            case .success(nil):
                self.downloadError = localizedString("This model isn't available in the catalog right now.")
            case .failure(let error):
                self.downloadError = error.localizedDescription
            }
        }
    }

    func cancelPendingDownload() {
        pendingConfirmation = nil
    }

    /// Starts without checks; call `requestDownload` for a user action.
    func download(_ model: ModelCatalogEntry, into library: LocalModelLibrary) {
        guard downloadTask == nil else { return }
        pendingConfirmation = nil
        completedModelID = nil
        searchTask?.cancel()
        hydrationTask?.cancel()
        isHydratingSizes = false
        downloadingModelID = model.id
        downloadStage = .queued
        downloadProgress = ModelCenterDownloadProgress(
            completedBytes: 0,
            totalBytes: model.estimatedSizeBytes ?? 0,
            stage: .queued,
            totalFiles: model.downloadFiles.count,
            isIndeterminate: true
        )
        downloadMessage = nil
        wasLastDownloadCancelled = false
        downloadError = nil
        failedDownloadModel = nil

        downloadTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let keepAwake = DownloadKeepAwake(modelName: ContentPolicy.shortModelName(model.id)) { [weak self] in
                self?.cancelDownload()
            }
            var succeeded = false
            defer { keepAwake.end(succeeded: succeeded) }
            var stagingURL: URL?

            do {
                try Task.checkCancellation()
                self.downloadStage = .preparing
                let snapshotURL = try await self.service.downloadSnapshot(for: model) { [weak self] progress in
                    self?.downloadStage = progress.stage
                    self?.downloadProgress = progress
                    keepAwake.report(progress.fractionCompleted)
                }
                stagingURL = snapshotURL
                try Task.checkCancellation()
                self.downloadStage = .finalizing
                self.isFinalizingDownload = true
                let previous = self.downloadProgress
                self.downloadProgress = ModelCenterDownloadProgress(
                    completedBytes: previous?.completedBytes ?? (model.estimatedSizeBytes ?? 0),
                    totalBytes: previous?.totalBytes ?? (model.estimatedSizeBytes ?? 0),
                    stage: .finalizing,
                    totalFiles: model.downloadFiles.count
                )
                try await library.registerDownloadedModel(from: snapshotURL, displayName: model.id)
                succeeded = true
                self.downloadStage = .completed
                self.completedModelID = model.id
                self.downloadProgress = ModelCenterDownloadProgress(
                    completedBytes: previous?.totalBytes ?? (model.estimatedSizeBytes ?? 0),
                    totalBytes: previous?.totalBytes ?? (model.estimatedSizeBytes ?? 0),
                    stage: .completed,
                    totalFiles: model.downloadFiles.count
                )
                self.downloadMessage = localizedString("Downloaded \(model.id). It is now available in your local library.")
            } catch {
                if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
                    self.downloadStage = .cancelled
                    self.wasLastDownloadCancelled = true
                    self.downloadMessage = localizedString("Download cancelled. Completed files remain in the Hugging Face cache and can be reused on retry.")
                } else {
                    self.downloadStage = .failed
                    self.failedDownloadModel = model
                    self.downloadError = error.localizedDescription
                }
            }

            if let stagingURL {
                await self.service.removeStagingDirectory(at: stagingURL)
            }
            let updatedCacheBytes = await self.service.partialCacheBytes(forRepositoryID: model.id)
            if let index = self.models.firstIndex(where: { $0.id == model.id }) {
                self.models[index] = self.models[index].withHydratedMetadata(
                    estimatedSizeBytes: nil,
                    estimatedWeightBytes: nil,
                    parameterCount: nil,
                    cachedPartialBytes: updatedCacheBytes
                )
            }
            self.downloadingModelID = nil
            self.downloadStage = nil
            self.isFinalizingDownload = false
            self.downloadProgress = nil
            self.downloadTask = nil
        }
    }

    func cancelDownload() {
        guard !isFinalizingDownload else { return }
        downloadTask?.cancel()
    }

    func retryDownload(into library: LocalModelLibrary) {
        guard let failedDownloadModel else { return }
        requestDownload(failedDownloadModel, into: library)
    }

    func dismissDownloadError() {
        downloadError = nil
    }

    /// Clears the completed or cancelled notice once it has been seen.
    func dismissDownloadMessage() {
        downloadMessage = nil
        wasLastDownloadCancelled = false
    }

    func completedModel(in library: LocalModelLibrary) -> LocalModel? {
        guard let completedModelID else { return nil }
        return library.models.first { $0.name == completedModelID }
    }

    /// Selects the freshly downloaded model for chat.
    func useCompletedDownload(in library: LocalModelLibrary) -> LocalModel? {
        guard let model = completedModel(in: library) else { return nil }
        library.selectModel(model)
        dismissCompletedDownload()
        return model
    }

    func dismissCompletedDownload() {
        completedModelID = nil
        dismissDownloadMessage()
    }
}
