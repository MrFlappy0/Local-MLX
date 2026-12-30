import Foundation
import OSLog

/// Portable archives: export, validated import and recovery of an interrupted import.
extension LocalConversationStore {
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
    /// - Parameter datingRestoredChats: the date given to restored chats. With iCloud sync on, a chat
    ///   deleted earlier would otherwise be deleted again, its old date being older than the deletion.
    func importBackup(
        from selectedURL: URL,
        datingRestoredChats restoreDate: Date? = nil
    ) throws -> LocalConversationBackupImport {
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

        return try importBackup(data: data, into: historyRootURL(), datingRestoredChats: restoreDate)
    }

    /// - Parameter mergingVersions: true when moving history between folders: a chat found on both
    ///   sides keeps its most recent version under its identity, and a copy only if the two diverged.
    func importBackup(
        data: Data,
        into rootURL: URL,
        mergingVersions: Bool = false,
        datingRestoredChats restoreDate: Date? = nil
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
        // iCloud can leave two files for one chat: a duplicate must not stop the app.
            var existingByID = Dictionary(snapshot.conversations.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var existingTitles = Set(snapshot.conversations.map { $0.title.folding(options: [.caseInsensitive], locale: .current) })
        var candidates: [LocalConversation] = []
        var replacements: [LocalConversation] = []
        var skippedDuplicateCount = 0
        var reassignedIdentityCount = 0

        for var source in archive.conversations {
            if existingByID[source.id] == nil, let restoreDate {
                source.updatedAt = restoreDate
            }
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
                    isArchived: source.isArchived,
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

    func recoverBackupImports(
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
}
