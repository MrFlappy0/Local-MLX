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

/// The same history without the transcripts, for lists and search.
nonisolated struct LocalConversationList: Sendable {
    let conversations: [ConversationSummary]
    let recoveredCorruptFiles: Int
}

actor LocalConversationStore {
    private struct IndexDocument: Codable {
        let schemaVersion: Int
        let conversationIDs: [UUID]
    }

    struct ConversationDocument: Codable {
        let schemaVersion: Int
        let conversation: LocalConversation
    }

    enum BackupImportState: String, Codable {
        case prepared
        case committed
    }

    struct BackupImportJournal: Codable {
        let schemaVersion: Int
        let stagingDirectory: String
        let conversationIDs: [UUID]
        var state: BackupImportState
    }

    enum StoreError: LocalizedError {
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

    static let schemaVersion = 1
    private static let indexFileName = "history-index.json"
    private static let quarantineFolderName = "Quarantine"
    static let maximumBackupSizeBytes = 256 * 1_024 * 1_024
    static let maximumBackupConversationCount = 10_000
    static let maximumBackupMessageCount = 250_000
    static let backupImportJournalSuffix = ".backup-import.journal.json"
    private static let customHistoryFolderName = "Local MLX Conversations"
    private static let storageBookmarkKey = "localMLX.conversations.storageFolderBookmark"

    private let injectedRootURL: URL?
    let fileManager = FileManager.default
    private var selectedStorageParentURL: URL?
    private var isAccessingSelectedStorage = false
    /// Titles generated in this run, so a save prepared before the title arrived cannot restore the placeholder.
    private var generatedTitles: [UUID: (placeholder: String, title: String)] = [:]

    /// What a list needs of one file, kept until the file changes.
    private struct IndexedConversation {
        let modified: Date?
        let size: Int?
        let summary: ConversationSummary
        let searchText: ConversationSearchText
    }
    private var indexedConversations: [String: IndexedConversation] = [:]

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

    func load(in rootURL: URL) throws -> LocalConversationSnapshot {
        var conversations: [LocalConversation] = []
        let recoveredCorruptFiles = try readFiles(in: rootURL) { conversation, _, _ in
            conversations.append(conversation)
        }
        conversations.sort(by: Self.isMoreRecent)
        return LocalConversationSnapshot(
            conversations: conversations,
            recoveredCorruptFiles: recoveredCorruptFiles
        )
    }

    /// The history without its transcripts. Only the files changed since the last call are decoded.
    func list() throws -> LocalConversationList {
        var indexed: [String: IndexedConversation] = [:]
        let recoveredCorruptFiles = try readFiles(
            in: historyRootURL(),
            isKnown: { path, values in
                guard let known = indexedConversations[path],
                      known.modified == values.contentModificationDate, known.size == values.fileSize
                else { return false }
                indexed[path] = known
                return true
            },
            read: { conversation, path, values in
                indexed[path] = IndexedConversation(
                    modified: values.contentModificationDate,
                    size: values.fileSize,
                    summary: ConversationSummary(conversation),
                    searchText: ConversationSearchText(conversation)
                )
            }
        )
        indexedConversations = indexed
        return LocalConversationList(
            conversations: indexed.values.map(\.summary).sorted(by: ConversationSummary.isMoreRecent),
            recoveredCorruptFiles: recoveredCorruptFiles
        )
    }

    /// Searches titles, model names, and message text without sending history off device.
    func search(_ query: String) throws -> LocalConversationList {
        let list = try list()
        // Every word must appear somewhere in the chat, in any order, accents aside.
        let words = query.split(whereSeparator: \.isWhitespace).map { ConversationSearchText.folded(String($0)) }
        guard !words.isEmpty else { return list }

        let matches = Set(indexedConversations.values.filter { $0.searchText.contains(all: words) }.map(\.summary.id))
        return LocalConversationList(
            conversations: list.conversations.filter { matches.contains($0.id) },
            recoveredCorruptFiles: list.recoveredCorruptFiles
        )
    }

    /// Hands every readable chat file to `read` and quarantines the others, returning how many
    /// were damaged. A file that `isKnown` already has is not decoded again.
    private func readFiles(
        in rootURL: URL,
        isKnown: (String, URLResourceValues) -> Bool = { _, _ in false },
        read: (LocalConversation, String, URLResourceValues) -> Void
    ) throws -> Int {
        let indexResult = try readIndex(in: rootURL)
        try recoverBackupImports(
            in: rootURL,
            indexedIDs: indexResult.conversationIDs,
            indexWasRecovered: indexResult.recoveredCorruptFiles > 0
        )
        let discoveredIDs = try conversationIDs(in: rootURL)
        var recoveredCorruptFiles = indexResult.recoveredCorruptFiles

        for id in unique(indexResult.conversationIDs + discoveredIDs) {
            let fileURL = conversationURL(for: id, in: rootURL)
            guard fileManager.fileExists(atPath: fileURL.path) else { continue }

            let values = try fileURL.resourceValues(
                forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey, .fileSizeKey]
            )
            guard values.isRegularFile == true, values.isSymbolicLink != true else {
                try quarantine(fileURL, in: rootURL)
                recoveredCorruptFiles += 1
                continue
            }
            if isKnown(fileURL.path, values) { continue }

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
                read(document.conversation, fileURL.path, values)
            } catch {
                try quarantine(fileURL, in: rootURL)
                recoveredCorruptFiles += 1
            }
        }
        return recoveredCorruptFiles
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
        guard var conversation = try readConversation(id: id) else {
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
    func setArchived(_ archived: Bool, id: UUID) throws -> LocalConversation {
        guard var conversation = try readConversation(id: id) else {
            throw StoreError.conversationNotFound
        }
        conversation.isArchived = archived ? true : nil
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

    func delete(id: UUID) throws -> LocalConversationList {
        let rootURL = try historyRootURL()
        let list = try list()
        guard list.conversations.contains(where: { $0.id == id }) else {
            throw StoreError.conversationNotFound
        }

        let fileURL = conversationURL(for: id, in: rootURL)
        if fileManager.fileExists(atPath: fileURL.path) {
            try fileManager.removeItem(at: fileURL)
        }
        indexedConversations[fileURL.path] = nil
        generatedTitles[id] = nil

        let remaining = list.conversations.filter { $0.id != id }
        try writeIndex(remaining.map(\.id), to: rootURL)
        return LocalConversationList(conversations: remaining, recoveredCorruptFiles: list.recoveredCorruptFiles)
    }

    func exportMarkdown(id: UUID) throws -> String {
        guard let conversation = try readConversation(id: id) else {
            throw StoreError.conversationNotFound
        }
        return Self.markdown(for: conversation)
    }

    func export(id: UUID, as format: ExportFormat) throws -> Data {
        guard format != .markdown else { return Data(try exportMarkdown(id: id).utf8) }
        guard let conversation = try readConversation(id: id) else {
            throw StoreError.conversationNotFound
        }
        return ConversationExport.data(for: ConversationExport.elements(for: conversation), as: format)
    }

    func historyRootURL() throws -> URL {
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

    func conversationIDs(in rootURL: URL) throws -> [UUID] {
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

    func conversationURL(for id: UUID, in rootURL: URL) -> URL {
        rootURL.appendingPathComponent("\(id.uuidString).json")
    }

    func writeIndex(_ ids: [UUID], to rootURL: URL) throws {
        let document = IndexDocument(schemaVersion: Self.schemaVersion, conversationIDs: unique(ids))
        let data = try JSONEncoder().encode(document)
        try data.write(to: rootURL.appendingPathComponent(Self.indexFileName), options: .atomic)
    }

    func quarantine(_ fileURL: URL, in rootURL: URL) throws {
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

    func unique(_ ids: [UUID]) -> [UUID] {
        var seen = Set<UUID>()
        return ids.filter { seen.insert($0).inserted }
    }

    static func isMoreRecent(_ lhs: LocalConversation, _ rhs: LocalConversation) -> Bool {
        if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
        if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}
