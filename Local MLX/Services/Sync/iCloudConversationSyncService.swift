import Foundation

actor iCloudConversationSyncService {
    static let containerIdentifier = "iCloud.com.theonoel.LocalMLX"
    static let defaultTombstoneRetentionInterval: TimeInterval = 90 * 86_400

    private static let folderName = "LocalMLXConversations"
    private static let tombstonesFileName = "deleted-ids.json"
    private static let promptsFileName = "custom-prompts.json"
    private static let preferencesFileName = "preferences.json"
    private let injectedRemoteDirectory: URL?
    private let fileManager = FileManager.default
    let projects: ProjectSetupStore

    init(remoteDirectory: URL? = nil, projects: ProjectSetupStore = ProjectSetupStore()) {
        self.injectedRemoteDirectory = remoteDirectory?.standardizedFileURL
        self.projects = projects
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
            // Rounded, not truncated: a date read back must write the same text, or files are
            // rewritten forever.
            let formatted = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
                .format(date.addingTimeInterval(0.0005))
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
        let liveConversations = rawRemoteConversations.filter { conv in
            guard let deletedAt = tombstones[conv.id] else { return true }
            return conv.updatedAt > deletedAt
        }
        // Before any chat is saved here, so that none is answered with the shared memory by mistake.
        let remoteConversations = liveConversations.map(adoptingMemoryChoice)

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
        let uploadedIDs = Set((mergeResult.toUploadToRemote + mergeResult.conflictCopies).map(\.id))
        for conversation in liveConversations where !uploadedIDs.contains(conversation.id) {
            if let deletedAt = latestTombstones[conversation.id], conversation.updatedAt <= deletedAt {
                continue
            }
            if lacksMemoryMark(conversation) {
                try await writeRemoteConversation(conversation, into: remoteDir)
            }
        }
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

        var summary = iCloudSyncSummary(
            importedCount: mergeResult.updatedFromRemote.count,
            uploadedCount: uploadedCount,
            deletedCount: deletedCount,
            conflictCopyCount: conflictCopyCount,
            syncedAt: .now
        )
        summary.conversationCount = mergeResult.merged.count
        return summary
    }

    func syncCustomPrompts(with promptStore: CustomPromptLibraryStore) async throws -> Int {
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

    /// Skills live in a subfolder, which older builds skip instead of reading as conversations.
    /// Returns true when this device's skills changed.
    func syncCustomSkills(with store: LocalSkillStore) async throws -> Bool {
        let libraryDir = try requireRemoteDirectory().appendingPathComponent("Library", isDirectory: true)
        try fileManager.createDirectory(at: libraryDir, withIntermediateDirectories: true)
        let url = libraryDir.appendingPathComponent("custom-skills.json")

        var remote = iCloudSkillSyncDocument(schemaVersion: iCloudSkillSyncDocument.currentSchemaVersion, skills: [])
        if let data = try coordinatedReadData(at: url) {
            guard let document = try? Self.makeDecoder().decode(iCloudSkillSyncDocument.self, from: data),
                  document.schemaVersion == iCloudSkillSyncDocument.currentSchemaVersion else {
                throw iCloudSyncError.remoteMetadataUnreadable
            }
            remote = document
        }

        let merge = try await store.mergeRemoteSkills(remote.skills, remoteDeleted: remote.deleted ?? [:])
        if merge.needsUpload {
            let payload = iCloudSkillSyncDocument(
                schemaVersion: iCloudSkillSyncDocument.currentSchemaVersion,
                skills: merge.skills,
                deleted: merge.deleted
            )
            try await coordinatedWriteWithRetry(try Self.makeEncoder().encode(payload), to: url)
        }
        return merge.localChanged
    }

    /// Memories share the skills' subfolder, so older builds skip them.
    func syncMemories(with store: LocalMemoryStore) async throws {
        let libraryDir = try requireRemoteDirectory().appendingPathComponent("Library", isDirectory: true)
        try fileManager.createDirectory(at: libraryDir, withIntermediateDirectories: true)
        let url = libraryDir.appendingPathComponent("memory.json")

        var remote: MemoryDocument?
        if let data = try coordinatedReadData(at: url) {
            guard let document = try? Self.makeDecoder().decode(MemoryDocument.self, from: data),
                  document.schemaVersion == MemoryDocument.currentSchemaVersion else {
                throw iCloudSyncError.remoteMetadataUnreadable
            }
            remote = document
        }

        let merged = try await store.merge(remote ?? MemoryDocument())
        // Compare what would be written: the file keeps less date precision than memory does.
        let encoder = Self.makeEncoder()
        let data = try encoder.encode(merged)
        if try remote.map({ try encoder.encode($0) }) != data, remote != nil || merged != MemoryDocument() {
            try await coordinatedWriteWithRetry(data, to: url)
        }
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
        // A device that never synced preferences (epoch date) adopts what iCloud already holds.
        if let remote, remote.updatedAt > local.updatedAt || local.updatedAt == Date(timeIntervalSince1970: 0) {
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

    /// Writes one conversation. Returns false, without writing, when iCloud holds a copy newer than
    /// `baseline`: the caller must then run a full sync, which keeps both versions.
    @discardableResult
    func pushConversation(_ conversation: LocalConversation, replacing baseline: Date? = nil) async throws -> Bool {
        let remoteDir = try requireRemoteDirectory()
        try fileManager.createDirectory(at: remoteDir, withIntermediateDirectories: true)
        if let baseline {
            let url = remoteDir.appendingPathComponent("\(conversation.id.uuidString).json")
            try checkPlaceholderIfPresent(for: url)
            if let data = try coordinatedReadData(at: url),
               let remote = try? Self.makeDecoder().decode(LocalConversation.self, from: data),
               // The file keeps whole seconds only.
               remote.updatedAt.timeIntervalSince(baseline) > 1 {
                return false
            }
        }
        try await writeRemoteConversation(conversation, into: remoteDir)
        return true
    }

    func deleteRemoteConversation(id: UUID, deletedAt: Date = .now) async throws {
        let remoteDir = try requireRemoteDirectory()
        try fileManager.createDirectory(at: remoteDir, withIntermediateDirectories: true)

        // A deletion sent late must not remove a chat another device has edited since.
        if let data = try coordinatedReadData(at: remoteDir.appendingPathComponent("\(id.uuidString).json")),
           let remote = try? Self.makeDecoder().decode(LocalConversation.self, from: data),
           remote.updatedAt.timeIntervalSince(deletedAt) > 1 {
            return
        }

        var tombstones = try readTombstones(in: remoteDir)
        tombstones[id] = deletedAt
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
            return Dictionary(legacyIDs.map { ($0, Date.distantFuture) }, uniquingKeysWith: { first, _ in first })
        }
        throw iCloudSyncError.remoteMetadataUnreadable
    }

    func requireRemoteDirectory() throws -> URL {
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
        let data = try encoder.encode(markingMemoryChoice(conversation))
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

    func coordinatedReadData(at url: URL) throws -> Data? {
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

    func coordinatedWriteWithRetry(_ data: Data, to url: URL, maxAttempts: Int = 3) async throws {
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
