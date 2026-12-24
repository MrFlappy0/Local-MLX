import CryptoKit
import Foundation

nonisolated struct ConversationMergeResult: Equatable, Sendable {
    let merged: [LocalConversation]
    let updatedFromRemote: [LocalConversation]
    let toUploadToRemote: [LocalConversation]
    let conflictCopies: [LocalConversation]
}

nonisolated enum ConversationSyncMerger {
    /// Merges by conversation UUID, preserving genuine divergent edits as deterministic conflict copies
    /// while fast-forwarding clean linear continuations.
    static func merge(
        local: [LocalConversation],
        remote: [LocalConversation]
    ) throws -> ConversationMergeResult {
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
        var conflictCopiesByID: [UUID: LocalConversation] = [:]

        for id in allIDs {
            switch (localByID[id], remoteByID[id]) {
            case (.some(let localItem), .some(let remoteItem)):
                var localContent = localItem
                localContent.updatedAt = remoteItem.updatedAt
                let localContentData = try stableData(for: localContent)
                let remoteContentData = try stableData(for: remoteItem)
                let hasDivergentContent = localContentData != remoteContentData
                let timestampDelta = localItem.updatedAt.timeIntervalSince(remoteItem.updatedAt)
                let timestampsEssentiallyEqual = abs(timestampDelta) < 0.001
                let localWins: Bool

                if timestampsEssentiallyEqual, hasDivergentContent {
                    let localData = try stableData(for: localItem)
                    let remoteData = try stableData(for: remoteItem)
                    localWins = !localData.lexicographicallyPrecedes(remoteData)
                } else {
                    localWins = timestampDelta >= -0.001 && (localItem.updatedAt >= remoteItem.updatedAt || timestampsEssentiallyEqual)
                }

                let winningVersion = localWins ? localItem : remoteItem
                let losingVersion = localWins ? remoteItem : localItem
                let isCleanProgression = try isCleanFastForward(from: losingVersion, to: winningVersion)

                if hasDivergentContent && !isCleanProgression {
                    let conflictCopy = try makeConflictCopy(
                        of: losingVersion,
                        originalID: losingVersion.syncConflictOriginalID ?? id
                    )
                    conflictCopiesByID[conflictCopy.id] = conflictCopy
                    merged.append(conflictCopy)
                }

                if localWins {
                    merged.append(localItem)
                    if (!timestampsEssentiallyEqual && timestampDelta > 0) || (timestampsEssentiallyEqual && hasDivergentContent) {
                        toUploadToRemote.append(localItem)
                    }
                } else {
                    merged.append(remoteItem)
                    updatedFromRemote.append(remoteItem)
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

        merged.sort {
            if $0.updatedAt != $1.updatedAt {
                return $0.updatedAt > $1.updatedAt
            }
            return $0.id.uuidString < $1.id.uuidString
        }
        return ConversationMergeResult(
            merged: merged,
            updatedFromRemote: updatedFromRemote,
            toUploadToRemote: toUploadToRemote,
            conflictCopies: conflictCopiesByID.values.sorted { $0.id.uuidString < $1.id.uuidString }
        )
    }

    private static func isCleanFastForward(from older: LocalConversation, to newer: LocalConversation) throws -> Bool {
        guard newer.updatedAt > older.updatedAt,
              older.syncConflictOriginalID == nil,
              newer.syncConflictOriginalID == nil,
              older.systemInstruction == newer.systemInstruction || (older.systemInstruction ?? "").isEmpty,
              older.messages.count <= newer.messages.count
        else {
            return false
        }
        let prefix = Array(newer.messages.prefix(older.messages.count))
        if prefix == older.messages {
            return true
        }
        let encoder = iCloudConversationSyncService.makeEncoder()
        return try encoder.encode(prefix) == encoder.encode(older.messages)
    }

    private static func stableData(for conversation: LocalConversation) throws -> Data {
        let encoder = iCloudConversationSyncService.makeEncoder(prettyPrinted: false)
        return try encoder.encode(conversation)
    }

    private static func makeConflictCopy(
        of conversation: LocalConversation,
        originalID: UUID
    ) throws -> LocalConversation {
        let digest = SHA256.hash(data: try stableData(for: conversation))
        var bytes = Array(digest.prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        let copyID = UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))

        return LocalConversation(
            id: copyID,
            title: conversation.title,
            createdAt: conversation.createdAt,
            updatedAt: conversation.updatedAt,
            modelID: conversation.modelID,
            modelName: conversation.modelName,
            systemInstruction: conversation.systemInstruction,
            isPinned: conversation.isPinned,
            projectName: conversation.projectName,
            activeSkillIDs: conversation.activeSkillIDs,
            syncConflictOriginalID: originalID,
            messages: conversation.messages
        )
    }
}

nonisolated enum iCloudSyncAvailability: Equatable, Sendable {
    case available
    case signedOut
    case containerUnavailable
}

nonisolated struct iCloudSyncSummary: Equatable, Sendable {
    let importedCount: Int
    let uploadedCount: Int
    let deletedCount: Int
    let conflictCopyCount: Int
    let syncedAt: Date

    init(
        importedCount: Int,
        uploadedCount: Int,
        deletedCount: Int = 0,
        conflictCopyCount: Int = 0,
        syncedAt: Date
    ) {
        self.importedCount = importedCount
        self.uploadedCount = uploadedCount
        self.deletedCount = deletedCount
        self.conflictCopyCount = conflictCopyCount
        self.syncedAt = syncedAt
    }
}

enum iCloudSyncError: LocalizedError, Sendable {
    case signedOut
    case containerUnavailable
    case remoteConversationsDownloading
    case remoteConversationUnreadable
    case remoteMetadataUnreadable

    var errorDescription: String? {
        switch self {
        case .signedOut:
            localizedString("Sign in to iCloud in System Settings to synchronize conversations across devices.")
        case .containerUnavailable:
            localizedString("iCloud Drive container is not available on this build or Apple Account. Sign in to iCloud and ensure the iCloud capability is enabled in Xcode.")
        case .remoteConversationsDownloading:
            localizedString("iCloud is still downloading conversations. Try syncing again in a moment.")
        case .remoteConversationUnreadable:
            localizedString("A conversation in iCloud could not be read. Sync stopped to protect your data.")
        case .remoteMetadataUnreadable:
            localizedString("iCloud sync metadata could not be read. Sync stopped to prevent overwriting deleted or shared items.")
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
    var deleted: [String: Date]?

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
    static let containerIdentifier = "iCloud.com.theonoel.LocalMLX"
    static let defaultTombstoneRetentionInterval: TimeInterval = 90 * 86_400

    private static let folderName = "LocalMLXConversations"
    private static let tombstonesFileName = "deleted-ids.json"
    private static let promptsFileName = "custom-prompts.json"
    private static let preferencesFileName = "preferences.json"
    private let injectedRemoteDirectory: URL?
    private let fileManager = FileManager.default

    init(remoteDirectory: URL? = nil) {
        self.injectedRemoteDirectory = remoteDirectory?.standardizedFileURL
    }

    func availability() -> iCloudSyncAvailability {
        if injectedRemoteDirectory != nil {
            return .available
        }
        guard fileManager.ubiquityIdentityToken != nil else {
            return .signedOut
        }
        return resolvedRemoteDirectory() != nil ? .available : .containerUnavailable
    }

    nonisolated static func prunedTombstones(
        _ tombstones: [UUID: Date],
        existingRemoteIDs: Set<UUID>,
        now: Date = .now,
        retentionInterval: TimeInterval = defaultTombstoneRetentionInterval
    ) -> [UUID: Date] {
        tombstones.filter { id, deletedAt in
            if existingRemoteIDs.contains(id) {
                return true
            }
            if deletedAt == .distantFuture {
                return true
            }
            return now.timeIntervalSince(deletedAt) <= retentionInterval
        }
    }

    nonisolated static func makeEncoder(prettyPrinted: Bool = true) -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = prettyPrinted ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            let formatted = Date.ISO8601FormatStyle(includingFractionalSeconds: true).format(date)
            try container.encode(formatted)
        }
        return encoder
    }

    nonisolated static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
                return date
            }
            if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: false)) {
                return date
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid ISO8601 date string: \(text)"
            )
        }
        return decoder
    }

    func sync(with localStore: LocalConversationStore) async throws -> iCloudSyncSummary {
        let remoteDir = try requireRemoteDirectory()
        try fileManager.createDirectory(at: remoteDir, withIntermediateDirectories: true)

        let tombstones = try readTombstones(in: remoteDir)
        let rawRemoteConversations = try readRemoteConversations(in: remoteDir)
        let existingRemoteIDs = Set(rawRemoteConversations.map(\.id))
        let remoteConversations = rawRemoteConversations.filter { conv in
            guard let deletedAt = tombstones[conv.id] else { return true }
            return conv.updatedAt > deletedAt
        }

        let localConversations = try await localStore.load().conversations
        var deletedCount = 0
        var survivingLocal: [LocalConversation] = []
        survivingLocal.reserveCapacity(localConversations.count)
        for conv in localConversations {
            if let deletedAt = tombstones[conv.id], conv.updatedAt <= deletedAt {
                _ = try await localStore.delete(id: conv.id)
                deletedCount += 1
            } else {
                survivingLocal.append(conv)
            }
        }

        let mergeResult = try ConversationSyncMerger.merge(
            local: survivingLocal,
            remote: remoteConversations
        )

        // Re-read tombstones before writing back to remote so concurrent deleteRemoteConversation calls aren't overwritten.
        var latestTombstones = (try? readTombstones(in: remoteDir)) ?? tombstones
        for (id, date) in tombstones {
            if let existing = latestTombstones[id] {
                latestTombstones[id] = max(existing, date)
            } else {
                latestTombstones[id] = date
            }
        }

        var conflictCopyCount = 0
        for conflictCopy in mergeResult.conflictCopies {
            if let deletedAt = latestTombstones[conflictCopy.id], conflictCopy.updatedAt <= deletedAt {
                continue
            }
            _ = try await localStore.save(conflictCopy, preserveTimestamp: true)
            try await writeRemoteConversation(conflictCopy, into: remoteDir)
            conflictCopyCount += 1
        }
        for conversation in mergeResult.updatedFromRemote {
            if let deletedAt = latestTombstones[conversation.id], conversation.updatedAt <= deletedAt {
                continue
            }
            _ = try await localStore.save(conversation, preserveTimestamp: true)
        }

        var uploadedCount = 0
        for conversation in mergeResult.toUploadToRemote {
            if let deletedAt = latestTombstones[conversation.id], conversation.updatedAt <= deletedAt {
                continue
            }
            try await writeRemoteConversation(conversation, into: remoteDir)
            uploadedCount += 1
        }

        let postWriteTombstones = (try? readTombstones(in: remoteDir)) ?? latestTombstones
        for (id, date) in postWriteTombstones {
            if let existing = latestTombstones[id] {
                latestTombstones[id] = max(existing, date)
            } else {
                latestTombstones[id] = date
            }
        }
        let compactedTombstones = Self.prunedTombstones(
            latestTombstones,
            existingRemoteIDs: existingRemoteIDs
        )
        if compactedTombstones != postWriteTombstones {
            try await writeTombstones(compactedTombstones, into: remoteDir)
        }

        return iCloudSyncSummary(
            importedCount: mergeResult.updatedFromRemote.count,
            uploadedCount: uploadedCount,
            deletedCount: deletedCount,
            conflictCopyCount: conflictCopyCount,
            syncedAt: .now
        )
    }

    func syncCustomPrompts(with promptStore: CustomPromptLibraryStore = .shared) async throws -> Int {
        let remoteDir = try requireRemoteDirectory()
        try fileManager.createDirectory(at: remoteDir, withIntermediateDirectories: true)

        let remotePromptsURL = remoteDir.appendingPathComponent(Self.promptsFileName)
        let decoder = Self.makeDecoder()
        let remotePrompts: [CustomSystemPrompt]
        var remoteDeleted: [String: Date] = [:]
        if let data = try coordinatedReadData(at: remotePromptsURL) {
            guard let doc = try? decoder.decode(iCloudPromptSyncDocument.self, from: data) else {
                throw iCloudSyncError.remoteMetadataUnreadable
            }
            remotePrompts = doc.prompts
            remoteDeleted = doc.deleted ?? [:]
        } else {
            remotePrompts = []
        }

        let merge = try await promptStore.mergeRemotePrompts(remotePrompts, remoteDeleted: remoteDeleted)
        // Dates lose sub-second precision in the file, so compare the deleted IDs only.
        if !merge.toUpload.isEmpty || (!merge.merged.isEmpty && remotePrompts.isEmpty)
            || Set(merge.deleted.keys) != Set(remoteDeleted.keys) {
            let encoder = Self.makeEncoder()
            let payload = iCloudPromptSyncDocument(
                schemaVersion: iCloudPromptSyncDocument.currentSchemaVersion,
                prompts: merge.merged,
                deleted: merge.deleted
            )
            let data = try encoder.encode(payload)
            try await coordinatedWriteWithRetry(data, to: remotePromptsURL)
        }
        return merge.merged.count
    }

    func syncPreferences(local: iCloudSyncedPreferences) async throws -> iCloudSyncedPreferences {
        let remoteDir = try requireRemoteDirectory()
        try fileManager.createDirectory(at: remoteDir, withIntermediateDirectories: true)

        let remotePreferencesURL = remoteDir.appendingPathComponent(Self.preferencesFileName)
        let decoder = Self.makeDecoder()
        let remote: iCloudSyncedPreferences?
        if let data = try coordinatedReadData(at: remotePreferencesURL) {
            guard let decoded = try? decoder.decode(iCloudSyncedPreferences.self, from: data) else {
                throw iCloudSyncError.remoteMetadataUnreadable
            }
            remote = decoded
        } else {
            remote = nil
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
            let encoder = Self.makeEncoder()
            let data = try encoder.encode(resolved)
            try await coordinatedWriteWithRetry(data, to: remotePreferencesURL)
        }
        return resolved
    }

    func pushConversation(_ conversation: LocalConversation) async throws {
        let remoteDir = try requireRemoteDirectory()
        try fileManager.createDirectory(at: remoteDir, withIntermediateDirectories: true)
        try await writeRemoteConversation(conversation, into: remoteDir)
    }

    func deleteRemoteConversation(id: UUID) async throws {
        let remoteDir = try requireRemoteDirectory()
        try fileManager.createDirectory(at: remoteDir, withIntermediateDirectories: true)

        var tombstones = try readTombstones(in: remoteDir)
        tombstones[id] = .now
        try await writeTombstones(tombstones, into: remoteDir)

        let targetURL = remoteDir.appendingPathComponent("\(id.uuidString).json")
        try coordinatedDelete(at: targetURL)
    }

    private func writeTombstones(_ tombstones: [UUID: Date], into directory: URL) async throws {
        let tombstonesURL = directory.appendingPathComponent(Self.tombstonesFileName)
        let encoder = Self.makeEncoder()
        let doc = iCloudTombstoneDocument(
            schemaVersion: iCloudTombstoneDocument.currentSchemaVersion,
            deletedAtByID: tombstones
        )
        let data = try encoder.encode(doc)
        try await coordinatedWriteWithRetry(data, to: tombstonesURL)
    }

    private func readTombstones(in directory: URL) throws -> [UUID: Date] {
        let tombstonesURL = directory.appendingPathComponent(Self.tombstonesFileName)
        guard let data = try coordinatedReadData(at: tombstonesURL) else { return [:] }

        let decoder = Self.makeDecoder()
        if let versioned = try? decoder.decode(iCloudTombstoneDocument.self, from: data) {
            return versioned.deletedAtByID
        }
        if let legacyIDs = try? JSONDecoder().decode([UUID].self, from: data) {
            return Dictionary(uniqueKeysWithValues: legacyIDs.map { ($0, Date.distantFuture) })
        }
        throw iCloudSyncError.remoteMetadataUnreadable
    }

    private func requireRemoteDirectory() throws -> URL {
        if let injectedRemoteDirectory {
            return injectedRemoteDirectory
        }
        guard fileManager.ubiquityIdentityToken != nil else {
            throw iCloudSyncError.signedOut
        }
        guard let directory = resolvedRemoteDirectory() else {
            throw iCloudSyncError.containerUnavailable
        }
        return directory
    }

    private func resolvedRemoteDirectory() -> URL? {
        if let injectedRemoteDirectory {
            return injectedRemoteDirectory
        }
        guard let containerURL = fileManager.url(forUbiquityContainerIdentifier: Self.containerIdentifier)
            ?? fileManager.url(forUbiquityContainerIdentifier: nil) else {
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
            includingPropertiesForKeys: [
                .isRegularFileKey,
                .ubiquitousItemDownloadingStatusKey,
                .ubiquitousItemIsDownloadingKey,
            ],
            options: []
        )
        let decoder = Self.makeDecoder()

        var results: [LocalConversation] = []
        var hasPendingDownloads = false
        for fileURL in files {
            let ext = fileURL.pathExtension.lowercased()
            if ext == "icloud" {
                try? fileManager.startDownloadingUbiquitousItem(at: fileURL)
                hasPendingDownloads = true
                continue
            }
            guard ext == "json",
                  fileURL.lastPathComponent != Self.tombstonesFileName,
                  fileURL.lastPathComponent != Self.promptsFileName,
                  fileURL.lastPathComponent != Self.preferencesFileName
            else { continue }

            let resourceValues = try fileURL.resourceValues(forKeys: [
                .isRegularFileKey,
                .ubiquitousItemDownloadingStatusKey,
                .ubiquitousItemIsDownloadingKey,
            ])
            if resourceValues.ubiquitousItemIsDownloading == true {
                hasPendingDownloads = true
                continue
            }
            if resourceValues.ubiquitousItemDownloadingStatus == .notDownloaded {
                try? fileManager.startDownloadingUbiquitousItem(at: fileURL)
                hasPendingDownloads = true
                continue
            }
            guard resourceValues.isRegularFile == true else {
                throw iCloudSyncError.remoteConversationUnreadable
            }
            guard let data = try coordinatedReadData(at: fileURL),
                  let decoded = try? decoder.decode(LocalConversation.self, from: data)
            else {
                throw iCloudSyncError.remoteConversationUnreadable
            }
            results.append(decoded)
        }
        if hasPendingDownloads {
            throw iCloudSyncError.remoteConversationsDownloading
        }
        return results
    }

    private func writeRemoteConversation(_ conversation: LocalConversation, into directory: URL) async throws {
        let targetURL = directory.appendingPathComponent("\(conversation.id.uuidString).json")
        let encoder = Self.makeEncoder()
        let data = try encoder.encode(conversation)
        try await coordinatedWriteWithRetry(data, to: targetURL)
    }

    private func checkPlaceholderIfPresent(for url: URL) throws {
        let directory = url.deletingLastPathComponent()
        let fileName = url.lastPathComponent
        let candidates = [
            directory.appendingPathComponent("\(fileName).icloud"),
            directory.appendingPathComponent(".\(fileName).icloud"),
        ]
        for placeholderURL in candidates where fileManager.fileExists(atPath: placeholderURL.path) {
            try? fileManager.startDownloadingUbiquitousItem(at: placeholderURL)
            throw iCloudSyncError.remoteConversationsDownloading
        }
    }

    private func ensureDownloadedIfUbiquitous(at url: URL) throws {
        let values = try url.resourceValues(forKeys: [
            .ubiquitousItemDownloadingStatusKey,
            .ubiquitousItemIsDownloadingKey,
        ])
        if values.ubiquitousItemIsDownloading == true {
            throw iCloudSyncError.remoteConversationsDownloading
        }
        if values.ubiquitousItemDownloadingStatus == .notDownloaded {
            try? fileManager.startDownloadingUbiquitousItem(at: url)
            throw iCloudSyncError.remoteConversationsDownloading
        }
    }

    private func coordinatedReadData(at url: URL) throws -> Data? {
        try checkPlaceholderIfPresent(for: url)
        guard fileManager.fileExists(atPath: url.path) else {
            return nil
        }
        try ensureDownloadedIfUbiquitous(at: url)

        var readResult: Result<Data, Error>?
        var coordError: NSError?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordError) { coordinatedURL in
            readResult = Result { try Data(contentsOf: coordinatedURL) }
        }
        if let coordError {
            throw coordError
        }
        guard let readResult else {
            return nil
        }
        do {
            return try readResult.get()
        } catch let cocoaError as CocoaError where cocoaError.code == .fileReadNoSuchFile {
            return nil
        } catch let posixError as POSIXError where posixError.code == .ENOENT {
            return nil
        }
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

    private func coordinatedDelete(at url: URL) throws {
        guard fileManager.fileExists(atPath: url.path) else { return }
        var coordError: NSError?
        var deleteError: Error?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(writingItemAt: url, options: .forDeleting, error: &coordError) { coordinatedURL in
            do {
                if fileManager.fileExists(atPath: coordinatedURL.path) {
                    try fileManager.removeItem(at: coordinatedURL)
                }
            } catch {
                deleteError = error
            }
        }
        if let coordError { throw coordError }
        if let deleteError { throw deleteError }
    }
}
