import Foundation
import MLXLMCommon
import MLXVLM

actor ModelLibraryRepository {
    private let fileManager = FileManager.default
    private let indexFileName = "library.json"
    private let injectedRootURL: URL?
    private var activeOperationFolders: Set<String> = []
    private var didCleanupOrphanedDirectories = false

    init(rootURL: URL? = nil) {
        injectedRootURL = rootURL
    }

    func load() throws -> ModelLibrarySnapshot {
        let rootURL = try libraryRootURL()
        let indexURL = rootURL.appendingPathComponent(indexFileName)
        guard fileManager.fileExists(atPath: indexURL.path) else {
            return try recoveredSnapshot(under: rootURL)
        }

        let index: ModelLibraryIndex
        do {
            let data = try Data(contentsOf: indexURL)
            index = try JSONDecoder().decode(ModelLibraryIndex.self, from: data)
        } catch {
            let quarantineURL = rootURL.appendingPathComponent("library.corrupted-\(UUID().uuidString).json")
            try fileManager.moveItem(at: indexURL, to: quarantineURL)
            return try recoveredSnapshot(under: rootURL)
        }
        let models = index.models.filter { model in
            guard let folderURL = modelDirectoryURL(for: model, under: rootURL) else {
                return false
            }
            guard let values = try? folderURL.resourceValues(
                forKeys: [.isDirectoryKey, .isSymbolicLinkKey]
            ) else {
                return false
            }
            return values.isDirectory == true && values.isSymbolicLink != true
        }
        let selectedModelID = index.selectedModelID.flatMap { selectedID in
            models.contains { $0.id == selectedID } ? selectedID : nil
        } ?? models.first?.id

        return ModelLibrarySnapshot(models: models, selectedModelID: selectedModelID)
    }

    /// Without a readable index, the models still on disk are listed again instead of
    /// leaving their files unused. Their folder name is their identifier.
    private func recoveredSnapshot(under rootURL: URL) throws -> ModelLibrarySnapshot {
        let folders = (try? fileManager.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .creationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        let models = folders.compactMap { folder -> LocalModel? in
            guard let id = UUID(uuidString: folder.lastPathComponent),
                  let values = try? folder.resourceValues(
                      forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .creationDateKey]
                  ),
                  values.isDirectory == true, values.isSymbolicLink != true,
                  let files = try? fileManager.contentsOfDirectory(atPath: folder.path),
                  files.contains(where: { $0.hasSuffix(".safetensors") }),
                  let data = try? Data(contentsOf: folder.appendingPathComponent("config.json")),
                  let configuration = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { return nil }
            let written = (configuration["_name_or_path"] as? String)?
                .split(separator: "/").last.map(String.init)
            let type = configuration["model_type"] as? String ?? "model"
            return LocalModel(
                id: id,
                name: written ?? "\(type) (\(id.uuidString.prefix(4)))",
                directoryName: folder.lastPathComponent,
                importedAt: values.creationDate ?? .now,
                kind: configuration["vision_config"] == nil ? .text : .vision
            )
        }
        .sorted { $0.importedAt < $1.importedAt }
        if !models.isEmpty {
            try save(models, selectedModelID: models.first?.id, to: rootURL)
        }
        return ModelLibrarySnapshot(models: models, selectedModelID: models.first?.id)
    }

    func importModel(from selectedURL: URL) async throws -> LocalModel {
        guard selectedURL.startAccessingSecurityScopedResource() else {
            throw ModelLibraryError.folderAccessUnavailable
        }
        defer { selectedURL.stopAccessingSecurityScopedResource() }

        let kind = try await validateModelFolder(at: selectedURL)

        let existingSnapshot = try load()
        let id = UUID()
        let directoryName = id.uuidString
        let rootURL = try libraryRootURL()
        let destinationURL = rootURL.appendingPathComponent(directoryName, isDirectory: true)

        let model = LocalModel(
            id: id,
            name: selectedURL.lastPathComponent,
            directoryName: directoryName,
            importedAt: .now
        )

        let stagingFolderName = ".\(directoryName).importing"
        let stagingURL = rootURL.appendingPathComponent(stagingFolderName, isDirectory: true)
        activeOperationFolders.insert(stagingFolderName)
        defer { activeOperationFolders.remove(stagingFolderName) }

        do {
            try fileManager.copyItem(at: selectedURL, to: stagingURL)
            let stagedKind = try await validateModelFolder(at: stagingURL)
            guard stagedKind == kind else { throw ModelLibraryError.invalidModelFolder }
            try fileManager.moveItem(at: stagingURL, to: destinationURL)

            let selectedModelID = existingSnapshot.selectedModelID ?? model.id
            let importedModel = LocalModel(
                id: model.id,
                name: model.name,
                directoryName: model.directoryName,
                importedAt: model.importedAt,
                kind: kind
            )
            try save(existingSnapshot.models + [importedModel], selectedModelID: selectedModelID, to: rootURL)
            return importedModel
        } catch {
            try? fileManager.removeItem(at: stagingURL)
            try? fileManager.removeItem(at: destinationURL)
            throw error
        }
    }

    /// Registers an app-downloaded snapshot without requiring a security-scoped
    /// bookmark. It adopts the app-owned temporary snapshot into UUID-owned storage
    /// when possible, avoiding a second full copy of large model weights. The staged
    /// snapshot is validated again before it becomes visible in the index.
    func importDownloadedModel(from sourceURL: URL, displayName: String) async throws -> LocalModel {
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw ModelLibraryError.invalidModelFolder }

        let kind = try await validateModelFolder(at: sourceURL)
        let existingSnapshot = try load()
        guard !existingSnapshot.models.contains(where: { $0.name == name }) else {
            throw ModelLibraryError.modelAlreadyImported
        }

        let id = UUID()
        let directoryName = id.uuidString
        let rootURL = try libraryRootURL()
        let destinationURL = rootURL.appendingPathComponent(directoryName, isDirectory: true)
        let stagingFolderName = ".\(directoryName).importing"
        let stagingURL = rootURL.appendingPathComponent(stagingFolderName, isDirectory: true)
        activeOperationFolders.insert(stagingFolderName)
        defer { activeOperationFolders.remove(stagingFolderName) }
        let model = LocalModel(
            id: id,
            name: name,
            directoryName: directoryName,
            importedAt: .now
        )

        do {
            try adoptDownloadedSnapshot(from: sourceURL, into: stagingURL)
            let stagedKind = try await validateModelFolder(at: stagingURL)
            guard stagedKind == kind else { throw ModelLibraryError.invalidModelFolder }
            try fileManager.moveItem(at: stagingURL, to: destinationURL)

            let selectedModelID = existingSnapshot.selectedModelID ?? model.id
            let importedModel = LocalModel(
                id: model.id,
                name: model.name,
                directoryName: model.directoryName,
                importedAt: model.importedAt,
                kind: kind
            )
            try save(existingSnapshot.models + [importedModel], selectedModelID: selectedModelID, to: rootURL)
            return importedModel
        } catch {
            try? fileManager.removeItem(at: stagingURL)
            try? fileManager.removeItem(at: destinationURL)
            throw error
        }
    }

    /// The downloader creates this source specifically for registration, so it is
    /// safe to consume it. A same-volume move is normally an inexpensive rename;
    /// retain a copy fallback for temporary and application-support directories
    /// that happen to live on different volumes.
    private func adoptDownloadedSnapshot(from sourceURL: URL, into stagingURL: URL) throws {
        do {
            try fileManager.moveItem(at: sourceURL, to: stagingURL)
        } catch {
            guard fileManager.fileExists(atPath: sourceURL.path) else { throw error }
            if fileManager.fileExists(atPath: stagingURL.path) {
                try fileManager.removeItem(at: stagingURL)
            }
            try fileManager.copyItem(at: sourceURL, to: stagingURL)
        }
    }

    func selectModel(withID selectedModelID: UUID) throws -> ModelLibrarySnapshot {
        let snapshot = try load()
        guard snapshot.models.contains(where: { $0.id == selectedModelID }) else {
            throw ModelLibraryError.modelNotFound
        }

        let rootURL = try libraryRootURL()
        try save(snapshot.models, selectedModelID: selectedModelID, to: rootURL)
        return ModelLibrarySnapshot(models: snapshot.models, selectedModelID: selectedModelID)
    }

    func removeModel(withID modelID: UUID) throws -> ModelLibrarySnapshot {
        let snapshot = try load()
        guard let model = snapshot.models.first(where: { $0.id == modelID }) else {
            throw ModelLibraryError.modelNotFound
        }

        let rootURL = try libraryRootURL()
        guard let modelURL = modelDirectoryURL(for: model, under: rootURL),
              let values = try? modelURL.resourceValues(
                  forKeys: [.isDirectoryKey, .isSymbolicLinkKey]
              ),
              values.isDirectory == true,
              values.isSymbolicLink != true
        else {
            throw ModelLibraryError.modelNotFound
        }

        let removalFolderName = ".\(model.id.uuidString).removing"
        let removalURL = rootURL.appendingPathComponent(
            removalFolderName,
            isDirectory: true
        )
        guard !fileManager.fileExists(atPath: removalURL.path),
              !activeOperationFolders.contains(removalFolderName) else {
            throw ModelLibraryError.operationInProgress
        }
        activeOperationFolders.insert(removalFolderName)
        defer { activeOperationFolders.remove(removalFolderName) }

        let remainingModels = snapshot.models.filter { $0.id != modelID }
        let nextSelectedModelID = snapshot.selectedModelID == modelID
            ? remainingModels.first?.id
            : snapshot.selectedModelID

        try fileManager.moveItem(at: modelURL, to: removalURL)
        do {
            try save(remainingModels, selectedModelID: nextSelectedModelID, to: rootURL)
        } catch {
            try? fileManager.moveItem(at: removalURL, to: modelURL)
            throw error
        }

        do {
            try fileManager.removeItem(at: removalURL)
        } catch {
            // Keep the index and model folder in sync if cleanup is rejected.
            do {
                try fileManager.moveItem(at: removalURL, to: modelURL)
                try save(snapshot.models, selectedModelID: snapshot.selectedModelID, to: rootURL)
            } catch {
                // Preserve the original removal error; the hidden operation folder
                // remains recoverable by the next library cleanup pass.
            }
            throw error
        }

        return ModelLibrarySnapshot(models: remainingModels, selectedModelID: nextSelectedModelID)
    }

    func storageDetails(for model: LocalModel) throws -> LocalModelStorageDetails {
        let modelURL = try directoryURL(for: model)
        try rejectSymbolicLinks(in: modelURL)
        var totalBytes: Int64 = 0
        if let enumerator = fileManager.enumerator(
            at: modelURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey],
            options: []
        ) {
            for case let fileURL as URL in enumerator {
                let values = try fileURL.resourceValues(
                    forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
                )
                guard values.isRegularFile == true,
                      values.isSymbolicLink != true,
                      let fileSize = values.fileSize
                else {
                    continue
                }
                totalBytes += Int64(fileSize)
            }
        }

        let configurationURL = modelURL.appendingPathComponent("config.json")
        let configuration = (try? Data(contentsOf: configurationURL))
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let maximumContextTokens = Self.maximumContextTokens(in: configuration)

        let quantization = configuration?["quantization_config"] as? [String: Any]
        let quantizationBits = ["bits", "nbits", "weight_bits"]
            .compactMap { key in quantization?[key] as? NSNumber }
            .map(\.intValue)
            .first(where: { (1...16).contains($0) })

        return LocalModelStorageDetails(
            byteCount: totalBytes,
            architecture: configuration?["model_type"] as? String,
            maximumContextTokens: maximumContextTokens,
            quantizationBits: quantizationBits
        )
    }

    /// The context length a model declares in its configuration.
    nonisolated static func maximumContextTokens(inModelAt directoryURL: URL) -> Int? {
        let data = try? Data(contentsOf: directoryURL.appendingPathComponent("config.json"))
        return maximumContextTokens(in: data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] })
    }

    nonisolated private static func maximumContextTokens(in configuration: [String: Any]?) -> Int? {
        let contextConfiguration = configuration?["text_config"] as? [String: Any] ?? configuration
        return [
            "max_position_embeddings",
            "max_sequence_length",
            "max_seq_len",
            "n_positions",
            "seq_length",
            "context_length",
            "max_context_length"
        ]
        .compactMap { key in contextConfiguration?[key] as? NSNumber }
        .map(\.intValue)
        .first(where: { $0 > 0 && $0 <= 1_000_000 })
    }

    func directoryURL(for model: LocalModel) throws -> URL {
        let rootURL = try libraryRootURL()
        guard let directoryURL = modelDirectoryURL(for: model, under: rootURL),
              let values = try? directoryURL.resourceValues(
                  forKeys: [.isDirectoryKey, .isSymbolicLinkKey]
              ),
              values.isDirectory == true,
              values.isSymbolicLink != true
        else {
            throw ModelLibraryError.modelNotFound
        }
        return directoryURL
    }

    /// Performs a lightweight filesystem pre-check before import. MLX remains
    /// responsible for validating model architecture, tensors, and memory fit
    /// when the model is loaded.
    func validateModelFolder(at directoryURL: URL) async throws -> LocalModelKind {
        let resourceValues = try directoryURL.resourceValues(
            forKeys: [.isDirectoryKey, .isSymbolicLinkKey]
        )
        guard resourceValues.isDirectory == true else {
            throw ModelLibraryError.notAFolder
        }
        guard resourceValues.isSymbolicLink != true else {
            throw ModelLibraryError.folderContainsSymbolicLinks
        }

        try rejectSymbolicLinks(in: directoryURL)

        let fileNames = try fileManager.contentsOfDirectory(atPath: directoryURL.path)
        return try await Self.modelKind(in: directoryURL, fileNames: fileNames)
    }

    private func libraryRootURL() throws -> URL {
        if let injectedRootURL {
            try fileManager.createDirectory(
                at: injectedRootURL,
                withIntermediateDirectories: true
            )
            if !didCleanupOrphanedDirectories {
                didCleanupOrphanedDirectories = true
                removeOrphanedImportDirectories(in: injectedRootURL)
            }
            return injectedRootURL
        }

        guard let applicationSupportURL = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            throw ModelLibraryError.storageUnavailable
        }

        let rootURL = applicationSupportURL
            .appendingPathComponent("Local MLX", isDirectory: true)
            .appendingPathComponent("Models", isDirectory: true)
        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
        if !didCleanupOrphanedDirectories {
            didCleanupOrphanedDirectories = true
            removeOrphanedImportDirectories(in: rootURL)
        }
        return rootURL
    }

    private func modelDirectoryURL(named directoryName: String, under rootURL: URL) -> URL? {
        guard let directoryID = UUID(uuidString: directoryName),
              directoryID.uuidString.caseInsensitiveCompare(directoryName) == .orderedSame
        else {
            return nil
        }

        let directoryURL = rootURL.appendingPathComponent(directoryName, isDirectory: true)
        guard directoryURL.standardizedFileURL.deletingLastPathComponent()
                == rootURL.standardizedFileURL
        else {
            return nil
        }
        return directoryURL
    }

    private func modelDirectoryURL(for model: LocalModel, under rootURL: URL) -> URL? {
        guard model.directoryName == model.id.uuidString else { return nil }
        return modelDirectoryURL(named: model.directoryName, under: rootURL)
    }

    private func removeOrphanedImportDirectories(in rootURL: URL) {
        guard let contents = try? fileManager.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey]
        ) else {
            return
        }

        for url in contents {
            let name = url.lastPathComponent
            guard !activeOperationFolders.contains(name) else { continue }
            let operationSuffix: String
            if name.hasSuffix(".importing") {
                operationSuffix = ".importing"
            } else if name.hasSuffix(".removing") {
                operationSuffix = ".removing"
            } else {
                continue
            }
            guard name.hasPrefix(".") else { continue }
            let directoryName = String(name.dropFirst().dropLast(operationSuffix.count))
            guard let directoryID = UUID(uuidString: directoryName),
                  directoryID.uuidString.caseInsensitiveCompare(directoryName) == .orderedSame,
                  let values = try? url.resourceValues(
                      forKeys: [.isDirectoryKey, .isSymbolicLinkKey]
                  ),
                  values.isDirectory == true,
                  values.isSymbolicLink != true
            else {
                continue
            }
            try? fileManager.removeItem(at: url)
        }
    }

    private func rejectSymbolicLinks(in directoryURL: URL) throws {
        let children = try fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey]
        )

        for child in children {
            let values = try child.resourceValues(
                forKeys: [.isDirectoryKey, .isSymbolicLinkKey]
            )
            guard values.isSymbolicLink != true else {
                throw ModelLibraryError.folderContainsSymbolicLinks
            }
            if values.isDirectory == true {
                try rejectSymbolicLinks(in: child)
            }
        }
    }

    private func save(_ models: [LocalModel], selectedModelID: UUID?, to rootURL: URL) throws {
        let index = ModelLibraryIndex(models: models, selectedModelID: selectedModelID)
        let data = try JSONEncoder().encode(index)
        let indexURL = rootURL.appendingPathComponent(indexFileName)
        try data.write(to: indexURL, options: .atomic)
    }

    private static func modelKind(in directoryURL: URL, fileNames: [String]) async throws -> LocalModelKind {
        let hasConfiguration = fileNames.contains("config.json")
        let hasWeights = fileNames.contains { $0.hasSuffix(".safetensors") }
        let hasTokenizer = fileNames.contains { ["tokenizer.json", "tokenizer.model"].contains($0) }
            || (fileNames.contains("vocab.json") && fileNames.contains("merges.txt"))

        guard hasConfiguration && hasWeights && hasTokenizer else {
            throw ModelLibraryError.missingModelFiles
        }

        var classifiedKind: LocalModelKind = .text
        var modelType = ""
        var configurationData = Data()
        do {
            configurationData = try Data(contentsOf: directoryURL.appendingPathComponent("config.json"))
            guard let config = try JSONSerialization.jsonObject(with: configurationData) as? [String: Any],
                  let decodedModelType = config["model_type"] as? String,
                  !decodedModelType.isEmpty
            else {
                throw ModelLibraryError.invalidModelFolder
            }
            modelType = decodedModelType
            guard !isAudioLanguageModel(config) else {
                throw ModelLibraryError.unsupportedAudioModel
            }
            classifiedKind = isVisionLanguageModel(config) ? .vision : .text

            let fileNameSet = Set(fileNames)
            for indexFile in fileNames where indexFile.hasSuffix(".safetensors.index.json") {
                let indexData = try Data(contentsOf: directoryURL.appendingPathComponent(indexFile))
                guard let index = try JSONSerialization.jsonObject(with: indexData) as? [String: Any],
                      let weightMap = index["weight_map"] as? [String: String],
                      !weightMap.isEmpty,
                      Set(weightMap.values).isSubset(of: fileNameSet)
                else {
                    throw ModelLibraryError.invalidModelFolder
                }
            }
        } catch let error as ModelLibraryError {
            throw error
        } catch {
            throw ModelLibraryError.invalidModelFolder
        }

        if classifiedKind == .vision,
           !(await VLMTypeRegistry.shared.contains(modelType, configuration: configurationData)) {
            throw ModelLibraryError.unsupportedVisionModel
        }
        return classifiedKind
    }

    private static func isVisionLanguageModel(_ config: [String: Any]) -> Bool {
        ModelCenterCatalogPolicy.kind(from: config) == .vision
    }

    private static func isAudioLanguageModel(_ config: [String: Any]) -> Bool {
        let audioConfigurationKeys = ["audio_config", "audio_tower", "speech_config", "audio_token_id"]
        if audioConfigurationKeys.contains(where: { config[$0] != nil }) {
            return true
        }

        let modelType = (config["model_type"] as? String ?? "").lowercased()
        let architectures = (config["architectures"] as? [String] ?? []).map { $0.lowercased() }
        return ([modelType] + architectures).contains { identifier in
            ["audio", "speech", "whisper", "parler"].contains(where: identifier.contains)
        }
    }
}

nonisolated struct ModelLibrarySnapshot: Sendable {
    let models: [LocalModel]
    let selectedModelID: UUID?
}

nonisolated struct LocalModelStorageDetails: Sendable {
    let byteCount: Int64
    let architecture: String?
    let maximumContextTokens: Int?
    let quantizationBits: Int?
}

nonisolated struct ModelLibraryIndex: Codable, Sendable {
    let models: [LocalModel]
    let selectedModelID: UUID?
}

enum ModelLibraryError: LocalizedError, Sendable {
    case folderAccessUnavailable
    case notAFolder
    case missingModelFiles
    case invalidModelFolder
    case unsupportedVisionModel
    case unsupportedAudioModel
    case folderContainsSymbolicLinks
    case storageUnavailable
    case modelNotFound
    case modelAlreadyImported
    case operationInProgress

    var errorDescription: String? {
        switch self {
        case .folderAccessUnavailable:
            localizedString("Local MLX couldn't access the selected folder. Choose it again from Files.")
        case .notAFolder:
            localizedString("Choose a model folder.")
        case .missingModelFiles:
            localizedString("This folder needs config.json, a tokenizer file, and .safetensors weights.")
        case .invalidModelFolder:
            localizedString("This folder has an invalid model configuration or an incomplete safetensors shard index.")
        case .unsupportedVisionModel:
            localizedString("This vision-language model uses an architecture that this version of MLX does not support.")
        case .unsupportedAudioModel:
            localizedString("Audio models are not supported yet. Choose a text or vision-language model.")
        case .folderContainsSymbolicLinks:
            localizedString("This model folder contains symbolic links. Export or copy the Hugging Face snapshot to a standalone folder without symbolic links, then import that folder.")
        case .storageUnavailable:
            localizedString("Local MLX couldn't find a location for model storage.")
        case .modelNotFound:
            localizedString("This model is no longer available in the local library.")
        case .modelAlreadyImported:
            localizedString("This model is already in your local library.")
        case .operationInProgress:
            localizedString("Wait for the current model operation to finish.")
        }
    }
}
