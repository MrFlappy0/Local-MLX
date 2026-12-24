import Foundation
import OSLog

/// Records failures of best-effort store operations that must not stop the caller.
/// Messages are logged as private, because they can contain user file paths.
nonisolated enum StoreDiagnostics {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "LocalMLX",
        category: "Stores"
    )

    static func recordFailure(_ error: Error, during operation: String) {
        logger.error("\(operation, privacy: .public) failed: \(error.localizedDescription, privacy: .private)")
    }
}

nonisolated struct LocalConversationSnapshot: Sendable {
    let conversations: [LocalConversation]
    let recoveredCorruptFiles: Int
}

actor LocalConversationStore {
    private struct IndexDocument: Codable {
        let schemaVersion: Int
        let conversationIDs: [UUID]
    }

    private struct ConversationDocument: Codable {
        let schemaVersion: Int
        let conversation: LocalConversation
    }

    private enum BackupImportState: String, Codable {
        case prepared
        case committed
    }

    private struct BackupImportJournal: Codable {
        let schemaVersion: Int
        let stagingDirectory: String
        let conversationIDs: [UUID]
        var state: BackupImportState
    }

    private enum StoreError: LocalizedError {
        case storageUnavailable
        case invalidStorageFolder
        case conversationNotFound
        case invalidTitle
        case couldNotPreserveCorruptFile
        case couldNotCommitImport

        var errorDescription: String? {
            switch self {
            case .storageUnavailable:
                localizedString("Local MLX couldn't find a location for conversation history.")
            case .invalidStorageFolder:
                localizedString("Choose an accessible folder for conversation history.")
            case .conversationNotFound:
                localizedString("This conversation is no longer available in local history.")
            case .invalidTitle:
                localizedString("Enter a conversation title.")
            case .couldNotPreserveCorruptFile:
                localizedString("Local MLX couldn't preserve a damaged history file. The original file was left untouched.")
            case .couldNotCommitImport:
                LocalConversationBackupError.couldNotCommitImport.localizedDescription
            }
        }
    }

    private static let schemaVersion = 1
    private static let indexFileName = "history-index.json"
    private static let quarantineFolderName = "Quarantine"
    private static let maximumBackupSizeBytes = 256 * 1_024 * 1_024
    private static let maximumBackupConversationCount = 10_000
    private static let maximumBackupMessageCount = 250_000
    private static let backupImportJournalSuffix = ".backup-import.journal.json"
    private static let customHistoryFolderName = "Local MLX Conversations"
    private static let storageBookmarkKey = "localMLX.conversations.storageFolderBookmark"

    private let injectedRootURL: URL?
    private let fileManager = FileManager.default
    private var selectedStorageParentURL: URL?
    private var isAccessingSelectedStorage = false
    /// Titles generated in this run, so a save prepared before the title arrived cannot restore the placeholder.
    private var generatedTitles: [UUID: (placeholder: String, title: String)] = [:]

    init(rootURL: URL? = nil) {
        injectedRootURL = rootURL?.standardizedFileURL
    }

    func storageRootURL() throws -> URL {
        try historyRootURL()
    }

    func usesCustomStorageFolder() -> Bool {
        injectedRootURL == nil
            && UserDefaults.standard.data(forKey: Self.storageBookmarkKey) != nil
    }

    #if os(macOS)
    /// Copies readable history to a separate user-selected folder before switching storage.
    /// The previous folder remains untouched so the user always retains the original files.
    func changeStorageFolder(to selectedFolder: URL?) throws -> URL {
        guard injectedRootURL == nil else { throw StoreError.storageUnavailable }

        var didStartSelectedAccess = false
        var keepSelectedAccess = false
        if let selectedFolder {
            didStartSelectedAccess = selectedFolder.startAccessingSecurityScopedResource()
            guard didStartSelectedAccess else { throw StoreError.storageUnavailable }

            let values = try selectedFolder.resourceValues(
                forKeys: [.isDirectoryKey, .isSymbolicLinkKey]
            )
            guard values.isDirectory == true, values.isSymbolicLink != true else {
                throw StoreError.invalidStorageFolder
            }
        }
        defer {
            if didStartSelectedAccess, !keepSelectedAccess, let selectedFolder {
                selectedFolder.stopAccessingSecurityScopedResource()
            }
        }

        let destinationRoot: URL
        if let selectedFolder {
            destinationRoot = selectedFolder
                .appendingPathComponent(Self.customHistoryFolderName, isDirectory: true)
            try Self.ensureDirectory(at: destinationRoot, fileManager: fileManager)
        } else {
            destinationRoot = try defaultHistoryRootURL()
        }

        let backup = try exportBackup()
        guard backup.data.count <= Self.maximumBackupSizeBytes else {
            throw LocalConversationBackupError.fileTooLarge
        }

        // Keep this migration synchronous within the actor so a conversation cannot
        // be saved between the export and the storage switch.
        _ = try importBackup(data: backup.data, into: destinationRoot, mergingVersions: true)

        if let selectedFolder {
            let bookmark = try selectedFolder.bookmarkData(
                options: [.withSecurityScope],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            UserDefaults.standard.set(bookmark, forKey: Self.storageBookmarkKey)
            if isAccessingSelectedStorage, let selectedStorageParentURL {
                selectedStorageParentURL.stopAccessingSecurityScopedResource()
            }
            selectedStorageParentURL = selectedFolder
            isAccessingSelectedStorage = true
            keepSelectedAccess = true
        } else {
            UserDefaults.standard.removeObject(forKey: Self.storageBookmarkKey)
            if isAccessingSelectedStorage, let selectedStorageParentURL {
                selectedStorageParentURL.stopAccessingSecurityScopedResource()
            }
            selectedStorageParentURL = nil
            isAccessingSelectedStorage = false
        }

        return destinationRoot
    }
    #endif

    /// Loads all valid conversations and preserves unreadable files in a local quarantine folder.
    func load() throws -> LocalConversationSnapshot {
        try load(in: historyRootURL())
    }

    private func load(in rootURL: URL) throws -> LocalConversationSnapshot {
        let indexResult = try readIndex(in: rootURL)
        try recoverBackupImports(
            in: rootURL,
            indexedIDs: indexResult.conversationIDs,
            indexWasRecovered: indexResult.recoveredCorruptFiles > 0
        )
        let discoveredIDs = try conversationIDs(in: rootURL)
        let orderedIDs = unique(indexResult.conversationIDs + discoveredIDs)

        var conversations: [LocalConversation] = []
        var recoveredCorruptFiles = indexResult.recoveredCorruptFiles

        for id in orderedIDs {
            let fileURL = conversationURL(for: id, in: rootURL)
            guard fileManager.fileExists(atPath: fileURL.path) else { continue }

            let values = try fileURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true else {
                try quarantine(fileURL, in: rootURL)
                recoveredCorruptFiles += 1
                continue
            }

            let data = try Data(contentsOf: fileURL)
            do {
                let document = try JSONDecoder().decode(ConversationDocument.self, from: data)
                guard document.schemaVersion == Self.schemaVersion,
                      document.conversation.id == id
                else {
                    throw DecodingError.dataCorrupted(
                        .init(codingPath: [], debugDescription: "Conversation file identity or version is invalid.")
                    )
                }
                conversations.append(document.conversation)
            } catch {
                try quarantine(fileURL, in: rootURL)
                recoveredCorruptFiles += 1
            }
        }

        conversations.sort(by: Self.isMoreRecent)
        return LocalConversationSnapshot(
            conversations: conversations,
            recoveredCorruptFiles: recoveredCorruptFiles
        )
    }

    /// Searches titles, model names, and message text without sending history off device.
    func search(_ query: String) throws -> LocalConversationSnapshot {
        let snapshot = try load()
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return snapshot }

        return LocalConversationSnapshot(
            conversations: snapshot.conversations.filter { conversation in
                conversation.title.localizedCaseInsensitiveContains(needle)
                    || (conversation.modelName?.localizedCaseInsensitiveContains(needle) ?? false)
                    || conversation.messages.contains {
                        $0.content.localizedCaseInsensitiveContains(needle)
                    }
            },
            recoveredCorruptFiles: snapshot.recoveredCorruptFiles
        )
    }

    /// Reads a single conversation file without decoding the entire history directory.
    func readConversation(id: UUID) throws -> LocalConversation? {
        let rootURL = try historyRootURL()
        let fileURL = conversationURL(for: id, in: rootURL)
        guard fileManager.fileExists(atPath: fileURL.path) else { return nil }

        let values = try fileURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else {
            try quarantine(fileURL, in: rootURL)
            return nil
        }

        let data = try Data(contentsOf: fileURL)
        do {
            let document = try JSONDecoder().decode(ConversationDocument.self, from: data)
            guard document.schemaVersion == Self.schemaVersion,
                  document.conversation.id == id
            else {
                throw DecodingError.dataCorrupted(
                    .init(codingPath: [], debugDescription: "Conversation file identity or version is invalid.")
                )
            }
            return document.conversation
        } catch {
            try quarantine(fileURL, in: rootURL)
            return nil
        }
    }

    /// Saves a full local conversation using atomic per-file writes without decoding unrelated transcripts.
    @discardableResult
    func save(_ conversation: LocalConversation, preserveTimestamp: Bool = false) throws -> LocalConversation {
        let rootURL = try historyRootURL()
        let indexResult = try readIndex(in: rootURL)
        try recoverBackupImports(
            in: rootURL,
            indexedIDs: indexResult.conversationIDs,
            indexWasRecovered: indexResult.recoveredCorruptFiles > 0
        )
        let discoveredIDs = try conversationIDs(in: rootURL)
        let existingIDs = unique(indexResult.conversationIDs + discoveredIDs)

        var savedConversation = conversation
        let trimmedTitle = conversation.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { throw StoreError.invalidTitle }
        savedConversation.title = trimmedTitle
        if let generated = generatedTitles[conversation.id], generated.placeholder == trimmedTitle {
            savedConversation.title = generated.title
        }
        if !preserveTimestamp {
            savedConversation.updatedAt = .now
        }

        let conversationData = try JSONEncoder().encode(
            ConversationDocument(schemaVersion: Self.schemaVersion, conversation: savedConversation)
        )
        try conversationData.write(to: conversationURL(for: savedConversation.id, in: rootURL), options: .atomic)

        let ids = [savedConversation.id] + existingIDs.filter { $0 != savedConversation.id }
        try writeIndex(ids, to: rootURL)
        return savedConversation
    }

    @discardableResult
    func rename(id: UUID, to title: String) throws -> LocalConversation {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { throw StoreError.invalidTitle }
        let snapshot = try load()
        guard var conversation = snapshot.conversations.first(where: { $0.id == id }) else {
            throw StoreError.conversationNotFound
        }
        conversation.title = trimmedTitle
        // An explicit rename always wins over a generated title.
        generatedTitles[id] = nil
        return try save(conversation)
    }

    /// Replaces the automatic title of a stored conversation. Returns nil, without writing, when the
    /// conversation was deleted or renamed. The check and the write happen in one actor turn.
    func applyGeneratedTitle(_ title: String, id: UUID) throws -> LocalConversation? {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty,
              var conversation = try readConversation(id: id),
              conversation.hasPlaceholderTitle,
              conversation.title != trimmedTitle
        else { return nil }
        let placeholder = conversation.title
        conversation.title = trimmedTitle
        let saved = try save(conversation)
        generatedTitles[id] = (placeholder, saved.title)
        return saved
    }

    @discardableResult
    func setPinned(_ pinned: Bool, id: UUID) throws -> LocalConversation {
        guard var conversation = try readConversation(id: id) else {
            throw StoreError.conversationNotFound
        }
        conversation.isPinned = pinned ? true : nil
        return try save(conversation)
    }

    @discardableResult
    func setProjectName(_ projectName: String?, id: UUID) throws -> LocalConversation {
        guard var conversation = try readConversation(id: id) else {
            throw StoreError.conversationNotFound
        }
        let trimmed = projectName?.trimmingCharacters(in: .whitespacesAndNewlines)
        conversation.projectName = trimmed?.isEmpty == false ? trimmed : nil
        return try save(conversation)
    }

    /// Sets the instruction only when the conversation has none, so a project never overwrites a chat's own text.
    @discardableResult
    func applyDefaultSystemInstruction(_ instruction: String, id: UUID) throws -> LocalConversation {
        guard var conversation = try readConversation(id: id) else {
            throw StoreError.conversationNotFound
        }
        let existing = conversation.systemInstruction?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard existing.isEmpty, !instruction.isEmpty else { return conversation }
        conversation.systemInstruction = instruction
        return try save(conversation)
    }

    @discardableResult
    func clearSyncConflictMarker(id: UUID) throws -> LocalConversation {
        guard var conversation = try readConversation(id: id) else {
            throw StoreError.conversationNotFound
        }
        conversation.syncConflictOriginalID = nil
        return try save(conversation)
    }

    func delete(id: UUID) throws -> LocalConversationSnapshot {
        let rootURL = try historyRootURL()
        let snapshot = try load()
        guard snapshot.conversations.contains(where: { $0.id == id }) else {
            throw StoreError.conversationNotFound
        }

        let fileURL = conversationURL(for: id, in: rootURL)
        if fileManager.fileExists(atPath: fileURL.path) {
            try fileManager.removeItem(at: fileURL)
        }
        generatedTitles[id] = nil

        let remainingIDs = snapshot.conversations
            .filter { $0.id != id }
            .sorted(by: Self.isMoreRecent)
            .map(\.id)
        try writeIndex(remainingIDs, to: rootURL)
        return LocalConversationSnapshot(
            conversations: snapshot.conversations.filter { $0.id != id },
            recoveredCorruptFiles: snapshot.recoveredCorruptFiles
        )
    }

    func exportMarkdown(id: UUID) throws -> String {
        let snapshot = try load()
        guard let conversation = snapshot.conversations.first(where: { $0.id == id }) else {
            throw StoreError.conversationNotFound
        }
        return Self.markdown(for: conversation)
    }

    /// Creates a versioned, portable JSON archive containing every readable local conversation.
    func exportBackup() throws -> LocalConversationBackupExport {
        let snapshot = try load()
        let archive = LocalConversationBackupArchive(conversations: snapshot.conversations)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(archive)
        return LocalConversationBackupExport(
            data: data,
            conversationCount: snapshot.conversations.count,
            quarantinedFileCount: snapshot.recoveredCorruptFiles
        )
    }

    /// Merges a validated archive. Existing conversations are never overwritten or removed.
    func importBackup(from selectedURL: URL) throws -> LocalConversationBackupImport {
        let didStartAccess = selectedURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccess { selectedURL.stopAccessingSecurityScopedResource() }
        }

        let values = try selectedURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else {
            throw LocalConversationBackupError.notARegularFile
        }
        if let fileSize = values.fileSize, fileSize > Self.maximumBackupSizeBytes {
            throw LocalConversationBackupError.fileTooLarge
        }

        let data = try Data(contentsOf: selectedURL, options: [.mappedIfSafe])
        guard data.count <= Self.maximumBackupSizeBytes else {
            throw LocalConversationBackupError.fileTooLarge
        }

        return try importBackup(data: data, into: historyRootURL())
    }

    /// - Parameter mergingVersions: true when moving history between folders: a chat found on both
    ///   sides keeps its most recent version under its identity, and a copy only if the two diverged.
    private func importBackup(
        data: Data,
        into rootURL: URL,
        mergingVersions: Bool = false
    ) throws -> LocalConversationBackupImport {
        guard data.count <= Self.maximumBackupSizeBytes else {
            throw LocalConversationBackupError.fileTooLarge
        }
        let archive: LocalConversationBackupArchive
        do {
            archive = try JSONDecoder().decode(LocalConversationBackupArchive.self, from: data)
        } catch {
            throw LocalConversationBackupError.invalidArchive
        }

        guard archive.format == LocalConversationBackupArchive.formatIdentifier else {
            throw LocalConversationBackupError.invalidArchive
        }
        guard archive.version == LocalConversationBackupArchive.currentVersion else {
            throw LocalConversationBackupError.unsupportedVersion(archive.version)
        }
        guard archive.conversations.count <= Self.maximumBackupConversationCount else {
            throw LocalConversationBackupError.tooManyConversations
        }
        try Self.validateBackupConversations(archive.conversations)

        let snapshot = try load(in: rootURL)
        var existingByID = Dictionary(uniqueKeysWithValues: snapshot.conversations.map { ($0.id, $0) })
        var existingTitles = Set(snapshot.conversations.map { $0.title.folding(options: [.caseInsensitive], locale: .current) })
        var candidates: [LocalConversation] = []
        var replacements: [LocalConversation] = []
        var skippedDuplicateCount = 0
        var reassignedIdentityCount = 0

        for var source in archive.conversations {
            if let existing = existingByID[source.id] {
                if existing == source {
                    skippedDuplicateCount += 1
                    continue
                }
                if mergingVersions {
                    let resolved = Self.reconcileVersions(existing, source)
                    if resolved.keep != existing {
                        replacements.append(resolved.keep)
                        existingByID[source.id] = resolved.keep
                    }
                    guard let aside = resolved.aside else { continue }
                    source = aside
                }

                let newTitle = Self.importedTitle(basedOn: source.title, existingTitles: existingTitles)
                let copy = LocalConversation(
                    id: UUID(),
                    title: newTitle,
                    createdAt: source.createdAt,
                    updatedAt: source.updatedAt,
                    modelID: source.modelID,
                    modelName: source.modelName,
                    systemInstruction: source.systemInstruction,
                    isPinned: source.isPinned,
                    projectName: source.projectName,
                    activeSkillIDs: source.activeSkillIDs,
                    syncConflictOriginalID: source.syncConflictOriginalID,
                    messages: source.messages
                )
                existingByID[copy.id] = copy
                existingTitles.insert(Self.titleKey(copy.title))
                candidates.append(copy)
                reassignedIdentityCount += 1
            } else {
                existingByID[source.id] = source
                existingTitles.insert(Self.titleKey(source.title))
                candidates.append(source)
            }
        }

        let encoder = JSONEncoder()
        // Each file is swapped atomically, and the older version is kept below as a copy when it diverged.
        func writeReplacements() throws {
            for conversation in replacements {
                try encoder.encode(ConversationDocument(schemaVersion: Self.schemaVersion, conversation: conversation))
                    .write(to: conversationURL(for: conversation.id, in: rootURL), options: .atomic)
            }
        }

        guard !candidates.isEmpty else {
            try writeReplacements()
            return LocalConversationBackupImport(
                importedCount: 0,
                skippedDuplicateCount: skippedDuplicateCount,
                reassignedIdentityCount: 0
            )
        }

        let transactionID = UUID()
        let stagingURL = rootURL.appendingPathComponent(".backup-import-\(transactionID.uuidString)", isDirectory: true)
        let journalURL = backupImportJournalURL(for: transactionID, in: rootURL)
        try fileManager.createDirectory(at: stagingURL, withIntermediateDirectories: false)
        defer {
            do {
                try fileManager.removeItem(at: stagingURL)
            } catch {
                StoreDiagnostics.recordFailure(error, during: "Removing backup import staging folder")
            }
        }

        var stagedFiles: [(source: URL, destination: URL)] = []
        let journal = BackupImportJournal(
            schemaVersion: 1,
            stagingDirectory: stagingURL.lastPathComponent,
            conversationIDs: candidates.map(\.id),
            state: .prepared
        )
        try writeBackupImportJournal(journal, to: journalURL)
        do {
            for conversation in candidates {
                let stagedURL = stagingURL.appendingPathComponent("\(conversation.id.uuidString).json")
                let conversationData = try encoder.encode(
                    ConversationDocument(schemaVersion: Self.schemaVersion, conversation: conversation)
                )
                try conversationData.write(to: stagedURL, options: .atomic)
                stagedFiles.append((stagedURL, conversationURL(for: conversation.id, in: rootURL)))
            }

            for file in stagedFiles {
                guard !fileManager.fileExists(atPath: file.destination.path) else {
                    throw LocalConversationBackupError.couldNotCommitImport
                }
                try fileManager.moveItem(at: file.source, to: file.destination)
            }

            let mergedIDs = (snapshot.conversations + candidates)
                .sorted(by: Self.isMoreRecent)
                .map(\.id)
            try writeIndex(mergedIDs, to: rootURL)

            // The index already names the imported conversations, so the import is committed.
            // These journal updates must not throw: a throw would roll back committed files.
            // Recovery treats a batch named in the index as committed if the journal is stale.
            var committedJournal = journal
            committedJournal.state = .committed
            do {
                try writeBackupImportJournal(committedJournal, to: journalURL)
            } catch {
                StoreDiagnostics.recordFailure(error, during: "Marking backup import journal committed")
            }
            do {
                try fileManager.removeItem(at: journalURL)
            } catch {
                StoreDiagnostics.recordFailure(error, during: "Removing committed backup import journal")
            }
        } catch {
            var rollbackSucceeded = true
            for file in stagedFiles where fileManager.fileExists(atPath: file.destination.path) {
                do {
                    try fileManager.removeItem(at: file.destination)
                } catch {
                    rollbackSucceeded = false
                }
            }
            if rollbackSucceeded {
                do {
                    try fileManager.removeItem(at: journalURL)
                } catch {
                    StoreDiagnostics.recordFailure(error, during: "Removing rolled-back backup import journal")
                }
            } else {
                throw StoreError.couldNotCommitImport
            }
            throw error
        }
        try writeReplacements()

        return LocalConversationBackupImport(
            importedCount: candidates.count,
            skippedDuplicateCount: skippedDuplicateCount,
            reassignedIdentityCount: reassignedIdentityCount
        )
    }

    /// When two history folders hold the same chat: the most recent version keeps its identity, and
    /// the other is set aside only if it holds something the recent one lacks.
    static func reconcileVersions(
        _ existing: LocalConversation,
        _ incoming: LocalConversation
    ) -> (keep: LocalConversation, aside: LocalConversation?) {
        let isIncomingNewer = incoming.updatedAt > existing.updatedAt
        let newer = isIncomingNewer ? incoming : existing
        let older = isIncomingNewer ? existing : incoming
        let isContinuation = newer.messages.starts(with: older.messages) {
            $0.id == $1.id && $0.content == $1.content
        }
        return (newer, isContinuation ? nil : older)
    }

    private static func validateBackupConversations(_ conversations: [LocalConversation]) throws {
        var ids = Set<UUID>()
        var messageCount = 0
        for conversation in conversations {
            guard ids.insert(conversation.id).inserted else {
                throw LocalConversationBackupError.duplicateConversationIDs
            }
            let title = conversation.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty,
                  title.count <= 512,
                  conversation.createdAt.timeIntervalSince1970.isFinite,
                  conversation.updatedAt.timeIntervalSince1970.isFinite
            else {
                throw LocalConversationBackupError.invalidConversation
            }
            messageCount += conversation.messages.count
            guard messageCount <= maximumBackupMessageCount else {
                throw LocalConversationBackupError.tooManyConversations
            }
            guard conversation.messages.allSatisfy({
                $0.content.utf8.count <= 16 * 1_024 * 1_024
                    && ($0.modelPrompt?.utf8.count ?? 0) <= 16 * 1_024 * 1_024
            }) else {
                throw LocalConversationBackupError.invalidConversation
            }
        }
    }

    private static func titleKey(_ title: String) -> String {
        title.folding(options: [.caseInsensitive], locale: .current)
    }

    private static func importedTitle(basedOn title: String, existingTitles: Set<String>) -> String {
        let suffix = String(localized: "Imported copy")
        var candidate = "\(title) (\(suffix))"
        var sequence = 2
        while existingTitles.contains(titleKey(candidate)) {
            candidate = "\(title) (\(suffix) \(sequence))"
            sequence += 1
        }
        return candidate
    }

    /// Moves a damaged journal aside. Failing to do so is logged, and recovery retries on the next launch.
    private func quarantineJournal(_ journalURL: URL, in rootURL: URL) {
        do {
            try quarantine(journalURL, in: rootURL)
        } catch {
            StoreDiagnostics.recordFailure(error, during: "Quarantining backup import journal")
        }
    }

    private func recoverBackupImports(
        in rootURL: URL,
        indexedIDs: [UUID],
        indexWasRecovered: Bool
    ) throws {
        let urls = try fileManager.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey]
        )
        let journals = urls.filter { $0.lastPathComponent.hasSuffix(Self.backupImportJournalSuffix) }
        guard !journals.isEmpty else { return }
        let indexedSet = Set(indexedIDs)

        for journalURL in journals {
            let journal: BackupImportJournal
            do {
                let values = try journalURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                guard values.isRegularFile == true, values.isSymbolicLink != true else {
                    try quarantine(journalURL, in: rootURL)
                    continue
                }
                journal = try JSONDecoder().decode(BackupImportJournal.self, from: Data(contentsOf: journalURL))
            } catch {
                StoreDiagnostics.recordFailure(error, during: "Reading backup import journal")
                quarantineJournal(journalURL, in: rootURL)
                continue
            }

            guard journal.schemaVersion == 1,
                  !journal.conversationIDs.isEmpty,
                  Set(journal.conversationIDs).count == journal.conversationIDs.count,
                  journal.stagingDirectory.hasPrefix(".backup-import-"),
                  !journal.stagingDirectory.contains("/")
            else {
                quarantineJournal(journalURL, in: rootURL)
                continue
            }

            let indexedImportCount = journal.conversationIDs.filter(indexedSet.contains).count
            let isCommitted = journal.state == .committed || indexedImportCount == journal.conversationIDs.count
            if !isCommitted {
                guard indexedImportCount == 0, !indexWasRecovered else {
                    // A damaged index cannot tell us whether this prepared batch crossed its commit point.
                    // Preserve the files and journal until the ambiguity is resolved.
                    throw StoreError.couldNotCommitImport
                }
                for id in journal.conversationIDs {
                    let importedURL = conversationURL(for: id, in: rootURL)
                    if fileManager.fileExists(atPath: importedURL.path) {
                        try fileManager.removeItem(at: importedURL)
                    }
                }
            } else {
                let stagingURL = rootURL.appendingPathComponent(journal.stagingDirectory, isDirectory: true)
                for id in journal.conversationIDs {
                    let destinationURL = conversationURL(for: id, in: rootURL)
                    guard !fileManager.fileExists(atPath: destinationURL.path) else { continue }
                    let stagedURL = stagingURL.appendingPathComponent("\(id.uuidString).json")
                    guard fileManager.fileExists(atPath: stagedURL.path) else {
                        throw StoreError.couldNotCommitImport
                    }
                    try fileManager.moveItem(at: stagedURL, to: destinationURL)
                }

                if indexedImportCount != journal.conversationIDs.count {
                    try writeIndex(unique(indexedIDs + journal.conversationIDs), to: rootURL)
                }
            }

            let stagingURL = rootURL.appendingPathComponent(journal.stagingDirectory, isDirectory: true)
            if fileManager.fileExists(atPath: stagingURL.path) {
                try fileManager.removeItem(at: stagingURL)
            }
            try fileManager.removeItem(at: journalURL)
        }
    }

    private func backupImportJournalURL(for id: UUID, in rootURL: URL) -> URL {
        rootURL.appendingPathComponent(".backup-import-\(id.uuidString)\(Self.backupImportJournalSuffix)")
    }

    private func writeBackupImportJournal(_ journal: BackupImportJournal, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(journal).write(to: url, options: .atomic)
    }

    static func markdown(for conversation: LocalConversation) -> String {
        var lines = [
            "# \(conversation.title)",
            "",
            "- \(localizedString("Created: \(conversation.createdAt.formatted(date: .long, time: .shortened))"))",
        ]
        if let modelName = conversation.modelName, !modelName.isEmpty {
            lines.append("- \(localizedString("Model: \(modelName)"))")
        }
        lines.append("")

        for message in conversation.messages {
            let speaker = message.role == .user ? localizedString("You") : (conversation.modelName ?? "Local MLX")
            lines.append("## \(speaker)")
            lines.append("")
            lines.append(message.content)
            lines.append("")

            if let attachments = message.attachments, !attachments.isEmpty {
                lines.append(localizedString("Attachments:"))
                for attachment in attachments {
                    let truncationNote = attachment.isTruncated
                        ? localizedString(" (extracted excerpt was truncated)")
                        : ""
                    lines.append("- \(attachment.fileName)\(truncationNote)")
                }
                lines.append("")
            }

            if message.role == .assistant, let metrics = message.generationMetrics {
                let speed = metrics.tokensPerSecond.map {
                    $0.formatted(.number.precision(.fractionLength(1))) + " tok/s"
                }
                if let speed {
                    let localizedSpeed = localizedString("Generation speed: \(speed)")
                    let sourceNote = metrics.usesEstimatedTokenCount
                        ? " (\(localizedString("estimated")))"
                        : ""
                    lines.append("_\(localizedSpeed)\(sourceNote)_")
                    lines.append("")
                }
            }
        }

        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }

    private func historyRootURL() throws -> URL {
        if let injectedRootURL {
            try fileManager.createDirectory(at: injectedRootURL, withIntermediateDirectories: true)
            return injectedRootURL
        }

        #if os(macOS)
        if let bookmark = UserDefaults.standard.data(forKey: Self.storageBookmarkKey) {
            var isStale = false
            let selectedFolder: URL
            do {
                selectedFolder = try URL(
                    resolvingBookmarkData: bookmark,
                    options: [.withSecurityScope],
                    relativeTo: nil,
                    bookmarkDataIsStale: &isStale
                )
            } catch {
                throw StoreError.invalidStorageFolder
            }

            let isSameFolder = selectedStorageParentURL?.standardizedFileURL
                == selectedFolder.standardizedFileURL
            var didStartAccess = false
            if !isAccessingSelectedStorage || !isSameFolder {
                if isAccessingSelectedStorage, let selectedStorageParentURL {
                    selectedStorageParentURL.stopAccessingSecurityScopedResource()
                }
                guard selectedFolder.startAccessingSecurityScopedResource() else {
                    selectedStorageParentURL = nil
                    isAccessingSelectedStorage = false
                    throw StoreError.storageUnavailable
                }
                selectedStorageParentURL = selectedFolder
                isAccessingSelectedStorage = true
                didStartAccess = true
            }

            do {
                let folderValues = try selectedFolder.resourceValues(
                    forKeys: [.isDirectoryKey, .isSymbolicLinkKey]
                )
                guard folderValues.isDirectory == true, folderValues.isSymbolicLink != true else {
                    throw StoreError.invalidStorageFolder
                }

                if isStale {
                    let refreshedBookmark = try selectedFolder.bookmarkData(
                        options: [.withSecurityScope],
                        includingResourceValuesForKeys: nil,
                        relativeTo: nil
                    )
                    UserDefaults.standard.set(refreshedBookmark, forKey: Self.storageBookmarkKey)
                }

                let rootURL = selectedFolder
                    .appendingPathComponent(Self.customHistoryFolderName, isDirectory: true)
                try Self.ensureDirectory(at: rootURL, fileManager: fileManager)
                return rootURL
            } catch {
                if didStartAccess {
                    selectedFolder.stopAccessingSecurityScopedResource()
                    selectedStorageParentURL = nil
                    isAccessingSelectedStorage = false
                }
                throw error
            }
        }

        if isAccessingSelectedStorage, let selectedStorageParentURL {
            selectedStorageParentURL.stopAccessingSecurityScopedResource()
        }
        selectedStorageParentURL = nil
        isAccessingSelectedStorage = false
        #endif

        return try defaultHistoryRootURL()
    }

    private func defaultHistoryRootURL() throws -> URL {
        guard let applicationSupportURL = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            throw StoreError.storageUnavailable
        }

        let rootURL = applicationSupportURL
            .appendingPathComponent("Local MLX", isDirectory: true)
            .appendingPathComponent("Conversations", isDirectory: true)
        try Self.ensureDirectory(at: rootURL, fileManager: fileManager)
        return rootURL
    }

    private static func ensureDirectory(at url: URL, fileManager: FileManager) throws {
        if fileManager.fileExists(atPath: url.path) {
            let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink != true else {
                throw StoreError.invalidStorageFolder
            }
            return
        }

        try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isDirectory == true, values.isSymbolicLink != true else {
            throw StoreError.invalidStorageFolder
        }
    }

    private func readIndex(in rootURL: URL) throws -> (conversationIDs: [UUID], recoveredCorruptFiles: Int) {
        let indexURL = rootURL.appendingPathComponent(Self.indexFileName)
        guard fileManager.fileExists(atPath: indexURL.path) else { return ([], 0) }

        let values = try indexURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else {
            try quarantine(indexURL, in: rootURL)
            return ([], 1)
        }

        let data = try Data(contentsOf: indexURL)
        do {
            let document = try JSONDecoder().decode(IndexDocument.self, from: data)
            guard document.schemaVersion == Self.schemaVersion else {
                throw DecodingError.dataCorrupted(
                    .init(codingPath: [], debugDescription: "History index version is unsupported.")
                )
            }
            return (document.conversationIDs, 0)
        } catch {
            try quarantine(indexURL, in: rootURL)
            return ([], 1)
        }
    }

    private func conversationIDs(in rootURL: URL) throws -> [UUID] {
        let urls = try fileManager.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey]
        )
        return urls.compactMap { url in
            guard url.pathExtension == "json",
                  url.lastPathComponent != Self.indexFileName
            else { return nil }
            let fileID = url.deletingPathExtension().lastPathComponent
            guard let id = UUID(uuidString: fileID),
                  id.uuidString.caseInsensitiveCompare(fileID) == .orderedSame
            else { return nil }
            return id
        }
    }

    private func conversationURL(for id: UUID, in rootURL: URL) -> URL {
        rootURL.appendingPathComponent("\(id.uuidString).json")
    }

    private func writeIndex(_ ids: [UUID], to rootURL: URL) throws {
        let document = IndexDocument(schemaVersion: Self.schemaVersion, conversationIDs: unique(ids))
        let data = try JSONEncoder().encode(document)
        try data.write(to: rootURL.appendingPathComponent(Self.indexFileName), options: .atomic)
    }

    private func quarantine(_ fileURL: URL, in rootURL: URL) throws {
        let quarantineURL = rootURL.appendingPathComponent(Self.quarantineFolderName, isDirectory: true)
        do {
            try fileManager.createDirectory(at: quarantineURL, withIntermediateDirectories: true)
            let destinationURL = quarantineURL.appendingPathComponent(
                "\(fileURL.lastPathComponent).\(UUID().uuidString).corrupt"
            )
            try fileManager.moveItem(at: fileURL, to: destinationURL)
        } catch {
            throw StoreError.couldNotPreserveCorruptFile
        }
    }

    private func unique(_ ids: [UUID]) -> [UUID] {
        var seen = Set<UUID>()
        return ids.filter { seen.insert($0).inserted }
    }

    private static func isMoreRecent(_ lhs: LocalConversation, _ rhs: LocalConversation) -> Bool {
        if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
        if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}
