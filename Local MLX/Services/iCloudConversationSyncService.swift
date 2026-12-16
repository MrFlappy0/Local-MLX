import Foundation

nonisolated struct ConversationMergeResult: Equatable, Sendable {
    let merged: [LocalConversation]
    let updatedFromRemote: [LocalConversation]
    let toUploadToRemote: [LocalConversation]
}

nonisolated enum ConversationSyncMerger {
    /// Non-destructive two-way merge by conversation UUID.
    /// Keeps the newer `updatedAt` version on conflict and preserves conversations present on only one side.
    static func merge(
        local: [LocalConversation],
        remote: [LocalConversation]
    ) -> ConversationMergeResult {
        let localByID = Dictionary(local.map { ($0.id, $0) }, uniquingKeysWith: { first, second in
            first.updatedAt >= second.updatedAt ? first : second
        })
        let remoteByID = Dictionary(remote.map { ($0.id, $0) }, uniquingKeysWith: { first, second in
            first.updatedAt >= second.updatedAt ? first : second
        })

        let allIDs = Set(localByID.keys).union(remoteByID.keys)
        var merged: [LocalConversation] = []
        var updatedFromRemote: [LocalConversation] = []
        var toUploadToRemote: [LocalConversation] = []

        for id in allIDs {
            switch (localByID[id], remoteByID[id]) {
            case (.some(let localItem), .some(let remoteItem)):
                if remoteItem.updatedAt > localItem.updatedAt {
                    merged.append(remoteItem)
                    updatedFromRemote.append(remoteItem)
                } else if localItem.updatedAt > remoteItem.updatedAt {
                    merged.append(localItem)
                    toUploadToRemote.append(localItem)
                } else {
                    merged.append(localItem)
                }
            case (.some(let localItem), .none):
                merged.append(localItem)
                toUploadToRemote.append(localItem)
            case (.none, .some(let remoteItem)):
                merged.append(remoteItem)
                updatedFromRemote.append(remoteItem)
            case (.none, .none):
                break
            }
        }

        merged.sort { $0.updatedAt > $1.updatedAt }
        return ConversationMergeResult(
            merged: merged,
            updatedFromRemote: updatedFromRemote,
            toUploadToRemote: toUploadToRemote
        )
    }
}

nonisolated enum iCloudSyncAvailability: Equatable, Sendable {
    case available
    case unavailable
}

nonisolated struct iCloudSyncSummary: Equatable, Sendable {
    let importedCount: Int
    let uploadedCount: Int
    let syncedAt: Date
}

enum iCloudSyncError: LocalizedError, Sendable {
    case containerUnavailable

    var errorDescription: String? {
        switch self {
        case .containerUnavailable:
            String(localized: "iCloud Drive container is not available on this build or Apple Account. Sign in to iCloud and ensure the iCloud capability is enabled in Xcode.")
        }
    }
}

private nonisolated struct iCloudTombstoneDocument: Codable, Sendable {
    let schemaVersion: Int
    var deletedAtByID: [UUID: Date]

    static let currentSchemaVersion = 1
}

private nonisolated struct iCloudPromptSyncDocument: Codable, Sendable {
    let schemaVersion: Int
    let prompts: [CustomSystemPrompt]

    static let currentSchemaVersion = 1
}

/// Non-sensitive user preferences safe to synchronize via private iCloud Drive.
/// Excludes model weights, GPU caches, API keys, MCP secrets, and device-specific performance profiles.
nonisolated struct iCloudSyncedPreferences: Codable, Equatable, Sendable {
    let schemaVersion: Int
    var updatedAt: Date
    var appearance: String
    var interfaceLanguage: String
    var enableThinking: Bool
    var autoUnloadIntervalSeconds: Int

    static let currentSchemaVersion = 1

    init(
        schemaVersion: Int = Self.currentSchemaVersion,
        updatedAt: Date = .now,
        appearance: String,
        interfaceLanguage: String,
        enableThinking: Bool,
        autoUnloadIntervalSeconds: Int
    ) {
        self.schemaVersion = schemaVersion
        self.updatedAt = updatedAt
        self.appearance = appearance
        self.interfaceLanguage = interfaceLanguage
        self.enableThinking = enableThinking
        self.autoUnloadIntervalSeconds = autoUnloadIntervalSeconds
    }
}

actor iCloudConversationSyncService {
    private static let folderName = "LocalMLXConversations"
    private static let promptsFileName = "custom-prompts.json"
    private static let preferencesFileName = "preferences.json"
    private let injectedRemoteDirectory: URL?
    private let fileManager = FileManager.default

    init(remoteDirectory: URL? = nil) {
        self.injectedRemoteDirectory = remoteDirectory?.standardizedFileURL
    }

    func availability() -> iCloudSyncAvailability {
        resolvedRemoteDirectory() != nil ? .available : .unavailable
    }

    func sync(with localStore: LocalConversationStore) async throws -> iCloudSyncSummary {
        guard let remoteDir = resolvedRemoteDirectory() else {
            throw iCloudSyncError.containerUnavailable
        }
        try fileManager.createDirectory(at: remoteDir, withIntermediateDirectories: true)

        let tombstones = readTombstones(in: remoteDir)
        let localConversations = try await localStore.load().conversations
        let remoteConversations = try readRemoteConversations(in: remoteDir)
            .filter { conv in
                guard let deletedAt = tombstones[conv.id] else { return true }
                return conv.updatedAt > deletedAt
            }
        let mergeResult = ConversationSyncMerger.merge(
            local: localConversations,
            remote: remoteConversations
        )

        for conversation in mergeResult.updatedFromRemote {
            _ = try await localStore.save(conversation, preserveTimestamp: true)
        }
        for conversation in mergeResult.toUploadToRemote {
            if let deletedAt = tombstones[conversation.id], conversation.updatedAt <= deletedAt {
                continue
            }
            try await writeRemoteConversation(conversation, into: remoteDir)
        }

        return iCloudSyncSummary(
            importedCount: mergeResult.updatedFromRemote.count,
            uploadedCount: mergeResult.toUploadToRemote.count,
            syncedAt: .now
        )
    }

    func syncCustomPrompts(with promptStore: CustomPromptLibraryStore = .shared) async throws -> Int {
        guard let remoteDir = resolvedRemoteDirectory() else {
            throw iCloudSyncError.containerUnavailable
        }
        try fileManager.createDirectory(at: remoteDir, withIntermediateDirectories: true)

        let remotePromptsURL = remoteDir.appendingPathComponent(Self.promptsFileName)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let remotePrompts: [CustomSystemPrompt]
        if let data = coordinatedRead(at: remotePromptsURL),
           let doc = try? decoder.decode(iCloudPromptSyncDocument.self, from: data) {
            remotePrompts = doc.prompts
        } else {
            remotePrompts = []
        }

        let merge = try await promptStore.mergeRemotePrompts(remotePrompts)
        if !merge.toUpload.isEmpty || (!merge.merged.isEmpty && remotePrompts.isEmpty) {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let payload = iCloudPromptSyncDocument(
                schemaVersion: iCloudPromptSyncDocument.currentSchemaVersion,
                prompts: merge.merged
            )
            let data = try encoder.encode(payload)
            try await coordinatedWriteWithRetry(data, to: remotePromptsURL)
        }
        return merge.merged.count
    }

    func syncPreferences(local: iCloudSyncedPreferences) async throws -> iCloudSyncedPreferences {
        guard let remoteDir = resolvedRemoteDirectory() else {
            throw iCloudSyncError.containerUnavailable
        }
        try fileManager.createDirectory(at: remoteDir, withIntermediateDirectories: true)

        let remotePreferencesURL = remoteDir.appendingPathComponent(Self.preferencesFileName)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let remote: iCloudSyncedPreferences? = if let data = coordinatedRead(at: remotePreferencesURL) {
            try? decoder.decode(iCloudSyncedPreferences.self, from: data)
        } else {
            nil
        }

        let resolved: iCloudSyncedPreferences
        let shouldUpload: Bool
        if let remote, remote.updatedAt > local.updatedAt {
            resolved = remote
            shouldUpload = false
        } else if let remote, remote.updatedAt == local.updatedAt, remote == local {
            resolved = local
            shouldUpload = false
        } else {
            resolved = local
            shouldUpload = true
        }

        if shouldUpload {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(resolved)
            try await coordinatedWriteWithRetry(data, to: remotePreferencesURL)
        }
        return resolved
    }

    func pushConversation(_ conversation: LocalConversation) async throws {
        guard let remoteDir = resolvedRemoteDirectory() else { return }
        try fileManager.createDirectory(at: remoteDir, withIntermediateDirectories: true)
        try await writeRemoteConversation(conversation, into: remoteDir)
    }

    func deleteRemoteConversation(id: UUID) async throws {
        guard let remoteDir = resolvedRemoteDirectory() else { return }
        try fileManager.createDirectory(at: remoteDir, withIntermediateDirectories: true)

        var tombstones = readTombstones(in: remoteDir)
        tombstones[id] = .now
        let tombstonesURL = remoteDir.appendingPathComponent("deleted-ids.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let doc = iCloudTombstoneDocument(
            schemaVersion: iCloudTombstoneDocument.currentSchemaVersion,
            deletedAtByID: tombstones
        )
        if let data = try? encoder.encode(doc) {
            try? await coordinatedWriteWithRetry(data, to: tombstonesURL)
        }

        let targetURL = remoteDir.appendingPathComponent("\(id.uuidString).json")
        if fileManager.fileExists(atPath: targetURL.path) {
            try? fileManager.removeItem(at: targetURL)
        }
    }

    private func readTombstones(in directory: URL) -> [UUID: Date] {
        let tombstonesURL = directory.appendingPathComponent("deleted-ids.json")
        guard let data = coordinatedRead(at: tombstonesURL) else { return [:] }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let versioned = try? decoder.decode(iCloudTombstoneDocument.self, from: data) {
            return versioned.deletedAtByID
        }
        if let legacyIDs = try? JSONDecoder().decode([UUID].self, from: data) {
            return Dictionary(uniqueKeysWithValues: legacyIDs.map { ($0, Date.distantFuture) })
        }
        return [:]
    }

    private func resolvedRemoteDirectory() -> URL? {
        if let injectedRemoteDirectory {
            return injectedRemoteDirectory
        }
        guard let containerURL = fileManager.url(forUbiquityContainerIdentifier: nil) else {
            return nil
        }
        return containerURL
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent(Self.folderName, isDirectory: true)
    }

    private func readRemoteConversations(in directory: URL) throws -> [LocalConversation] {
        guard fileManager.fileExists(atPath: directory.path) else { return [] }
        let files = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .ubiquitousItemDownloadingStatusKey],
            options: []
        )
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        var results: [LocalConversation] = []
        for fileURL in files {
            let ext = fileURL.pathExtension.lowercased()
            if ext == "icloud" {
                try? fileManager.startDownloadingUbiquitousItem(at: fileURL)
                continue
            }
            guard ext == "json",
                  fileURL.lastPathComponent != "deleted-ids.json",
                  fileURL.lastPathComponent != Self.promptsFileName,
                  fileURL.lastPathComponent != Self.preferencesFileName
            else { continue }
            if let data = coordinatedRead(at: fileURL),
               let decoded = try? decoder.decode(LocalConversation.self, from: data) {
                results.append(decoded)
            }
        }
        return results
    }

    private func writeRemoteConversation(_ conversation: LocalConversation, into directory: URL) async throws {
        let targetURL = directory.appendingPathComponent("\(conversation.id.uuidString).json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(conversation)
        try await coordinatedWriteWithRetry(data, to: targetURL)
    }

    private func coordinatedRead(at url: URL) -> Data? {
        var readData: Data?
        var coordError: NSError?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordError) { coordinatedURL in
            readData = try? Data(contentsOf: coordinatedURL)
        }
        return readData
    }

    private func coordinatedWriteWithRetry(_ data: Data, to url: URL, maxAttempts: Int = 3) async throws {
        var lastError: Error?
        for attempt in 0..<maxAttempts {
            do {
                try coordinatedWrite(data, to: url)
                return
            } catch {
                lastError = error
                if attempt + 1 < maxAttempts {
                    try? await Task.sleep(for: .milliseconds(150 * (attempt + 1)))
                }
            }
        }
        if let lastError {
            throw lastError
        }
    }

    private func coordinatedWrite(_ data: Data, to url: URL) throws {
        var coordError: NSError?
        var writeError: Error?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(writingItemAt: url, options: .forReplacing, error: &coordError) { coordinatedURL in
            do {
                try data.write(to: coordinatedURL, options: .atomic)
            } catch {
                writeError = error
            }
        }
        if let coordError { throw coordError }
        if let writeError { throw writeError }
    }
}
