import Foundation
import Observation

@MainActor
@Observable
final class LocalModelLibrary {
    private(set) var models: [LocalModel] = []
    private(set) var selectedModelID: UUID?
    private(set) var isLoading = true
    private(set) var isImporting = false
    private(set) var isUninstallingModel = false
    private(set) var errorMessage: String?

    private let repository = ModelLibraryRepository()
    private let isPreviewOnly: Bool
    private var repositoryOperation: Task<Void, Never>?
    private var pendingSelectionRequestID: UUID?

    var selectedModel: LocalModel? {
        guard let selectedModelID else { return nil }
        return models.first { $0.id == selectedModelID }
    }

    init() {
        self.isPreviewOnly = false
        enqueueRepositoryOperation { [weak self] in
            guard let self else { return }
            do {
                let snapshot = try await self.repository.load()
                self.models = snapshot.models
                if self.pendingSelectionRequestID == nil {
                    self.selectedModelID = snapshot.selectedModelID
                }
            } catch {
                self.errorMessage = error.localizedDescription
            }
            self.isLoading = false
        }
    }

    init(previewModels: [LocalModel], selectedModelID: UUID? = nil) {
        self.isPreviewOnly = true
        self.models = previewModels
        self.selectedModelID = selectedModelID ?? previewModels.first?.id
        self.isLoading = false
    }

    func importModel(from url: URL) {
        guard !isImporting, !isUninstallingModel else { return }

        errorMessage = nil
        isImporting = true

        enqueueRepositoryOperation { [weak self] in
            guard let self else { return }
            defer { self.isImporting = false }

            do {
                _ = try await self.repository.importModel(from: url)
                let snapshot = try await self.repository.load()
                self.models = snapshot.models
                if self.pendingSelectionRequestID == nil {
                    self.selectedModelID = snapshot.selectedModelID
                }
            } catch {
                self.errorMessage = error.localizedDescription
            }
        }
    }

    func registerDownloadedModel(from directoryURL: URL, displayName: String) async throws {
        guard !isImporting, !isUninstallingModel else {
            throw ModelLibraryError.operationInProgress
        }

        errorMessage = nil
        isImporting = true
        let previousOperation = repositoryOperation
        let operationTask = Task<Result<Void, Error>, Never> { @MainActor [weak self] in
            if let previousOperation {
                _ = await previousOperation.value
            }
            guard let self else { return .failure(CancellationError()) }
            defer { self.isImporting = false }
            do {
                _ = try await self.repository.importDownloadedModel(from: directoryURL, displayName: displayName)
                let snapshot = try await self.repository.load()
                self.models = snapshot.models
                if self.pendingSelectionRequestID == nil {
                    self.selectedModelID = snapshot.selectedModelID
                }
                return .success(())
            } catch {
                return .failure(error)
            }
        }
        repositoryOperation = Task { @MainActor in
            _ = await operationTask.value
        }
        try await operationTask.value.get()
    }

    func selectModel(_ model: LocalModel) {
        guard !isUninstallingModel,
              models.contains(where: { $0.id == model.id })
        else { return }

        let requestID = UUID()
        let previousSelectionID = selectedModelID
        pendingSelectionRequestID = requestID
        selectedModelID = model.id
        errorMessage = nil
        if isPreviewOnly {
            pendingSelectionRequestID = nil
            return
        }

        enqueueRepositoryOperation { [weak self] in
            guard let self else { return }
            do {
                let snapshot = try await self.repository.selectModel(withID: model.id)
                self.models = snapshot.models
                guard self.pendingSelectionRequestID == requestID else { return }
                self.selectedModelID = snapshot.selectedModelID
                self.pendingSelectionRequestID = nil
            } catch {
                guard self.pendingSelectionRequestID == requestID else { return }
                self.selectedModelID = previousSelectionID
                self.pendingSelectionRequestID = nil
                self.errorMessage = error.localizedDescription
            }
        }
    }

    func directoryURL(for model: LocalModel) async throws -> URL {
        try await repository.directoryURL(for: model)
    }

    func storageDetails(for model: LocalModel) async -> LocalModelStorageDetails? {
        try? await repository.storageDetails(for: model)
    }

    func uninstallModel(_ model: LocalModel) async throws {
        guard !isImporting, !isUninstallingModel else {
            throw ModelLibraryError.operationInProgress
        }
        guard models.contains(where: { $0.id == model.id }) else {
            throw ModelLibraryError.modelNotFound
        }

        isUninstallingModel = true
        errorMessage = nil
        defer { isUninstallingModel = false }

        await repositoryOperation?.value
        let snapshot = try await repository.removeModel(withID: model.id)
        models = snapshot.models
        selectedModelID = snapshot.selectedModelID
        pendingSelectionRequestID = nil
    }

    func report(_ error: Error) {
        errorMessage = error.localizedDescription
    }

    func clearError() {
        errorMessage = nil
    }

    private func enqueueRepositoryOperation(
        _ operation: @escaping @MainActor @Sendable () async -> Void
    ) {
        let previousOperation = repositoryOperation
        repositoryOperation = Task { @MainActor in
            await previousOperation?.value
            await operation()
        }
    }
}
