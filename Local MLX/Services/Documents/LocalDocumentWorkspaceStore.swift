import CryptoKit
import Foundation

/// A persistent, local-only collection of extracted document text.
/// Original file URLs and file contents are never sent to a service.
actor LocalDocumentWorkspaceStore {
    static let shared = LocalDocumentWorkspaceStore()

    static let maximumWorkspaces = 50
    static let maximumDocumentsPerWorkspace = 100
    static let maximumFilesPerImport = 25
    static let maximumWorkspaceBytes = 20 * 1_024 * 1_024
    /// About 20,000 vectors of 512 dimensions.
    static let maximumVectorBytes = 10 * 1_024 * 1_024
    /// New passages a search may read before it answers, about 1.5 s on Apple silicon.
    static let maximumWindowsPerSearch = 160
    static let maximumSemanticCandidates = 24

    private struct Archive: Codable {
        let schemaVersion: Int
        let workspace: DocumentWorkspace
    }

    struct VectorCacheHeader: Decodable {
        let schemaVersion: Int
    }

    struct VectorCacheArchive: Codable {
        let schemaVersion: Int
        let vectors: [String: DocumentPassageVectors]
    }

    private struct DocumentIdentity: Hashable {
        let fileName: String
        let format: String
        let extractedText: String
    }

    struct CachedSearchIndex {
        let updatedAt: Date
        let chunks: [Chunk]
        let tokenizedChunks: [[String]]
        let averageLength: Double
        var vectors: [String: DocumentPassageVectors] = [:]
        /// Passages no installed model can read, not asked again until the workspace changes.
        var unreadable: Set<String> = []
    }

    static let schemaVersion = 1
    static let vectorCacheVersion = 2
    let fileManager: FileManager
    let rootURL: URL
    private let extractor: LocalDocumentExtractor
    var searchIndexCache: [UUID: CachedSearchIndex] = [:]
    var indexingTasks: [UUID: Task<Void, Never>] = [:]
    var runningIndexing: Set<UUID> = []
    let embedding: any DocumentEmbedding
    let indexesInBackground: Bool

    init(
        rootURL: URL? = nil,
        fileManager: FileManager = .default,
        extractor: LocalDocumentExtractor = LocalDocumentExtractor(),
        embedding: any DocumentEmbedding = AppleDocumentEmbedding(),
        indexesInBackground: Bool = true
    ) {
        self.fileManager = fileManager
        let baseSupportURL = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? fileManager.temporaryDirectory
        self.rootURL = rootURL ?? baseSupportURL
            .appendingPathComponent("Local MLX", isDirectory: true)
            .appendingPathComponent("Document Workspaces", isDirectory: true)
        self.extractor = extractor
        self.embedding = embedding
        self.indexesInBackground = indexesInBackground
    }

    func workspaces() throws -> [DocumentWorkspace] {
        guard fileManager.fileExists(atPath: rootURL.path) else { return [] }
        try validateRootDirectory()

        let urls = try fileManager.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )

        var readable: [DocumentWorkspace] = []
        var failure: Error?
        for url in urls {
            guard let id = Self.workspaceID(from: url.lastPathComponent) else { continue }
            do {
                readable.append(try readWorkspace(id: id))
            } catch {
                StoreDiagnostics.recordFailure(error, during: "Reading a document workspace")
                failure = error
            }
        }
        // One damaged archive must not hide the others; its file stays where it is.
        if readable.isEmpty, let failure { throw failure }
        return readable.sorted { $0.updatedAt > $1.updatedAt }
    }

    func createWorkspace(named proposedName: String) throws -> DocumentWorkspace {
        let name = Self.normalizedWorkspaceName(proposedName)
        guard !name.isEmpty else { throw DocumentWorkspaceError.emptyName }
        guard name.count <= 80 else { throw DocumentWorkspaceError.nameTooLong }

        let current = try workspaces()
        guard current.count < Self.maximumWorkspaces else {
            throw DocumentWorkspaceError.workspaceLimitReached(Self.maximumWorkspaces)
        }

        let workspace = DocumentWorkspace(name: name)
        try save(workspace)
        return workspace
    }

    func renameWorkspace(id: UUID, to proposedName: String) throws -> DocumentWorkspace {
        let name = Self.normalizedWorkspaceName(proposedName)
        guard !name.isEmpty else { throw DocumentWorkspaceError.emptyName }
        guard name.count <= 80 else { throw DocumentWorkspaceError.nameTooLong }

        let existing = try readWorkspace(id: id)
        let renamed = DocumentWorkspace(
            id: existing.id,
            name: name,
            createdAt: existing.createdAt,
            updatedAt: .now,
            documents: existing.documents
        )
        try save(renamed)
        return renamed
    }

    /// Extracts the selected files first, then atomically publishes the updated workspace.
    /// The extractor owns and releases security-scoped access for each URL.
    func addDocuments(from urls: [URL], to workspaceID: UUID) async throws -> DocumentWorkspace {
        guard !urls.isEmpty else { throw DocumentWorkspaceError.noFilesSelected }
        guard urls.count <= Self.maximumFilesPerImport else {
            throw DocumentWorkspaceError.importLimitReached(Self.maximumFilesPerImport)
        }

        var extracted = [DocumentAttachment]()
        extracted.reserveCapacity(urls.count)
        for url in urls {
            try Task.checkCancellation()
            extracted.append(try await extractor.extract(from: url, includeVisionImageData: false))
        }

        let existing = try readWorkspace(id: workspaceID)
        var additions = [DocumentWorkspaceDocument]()
        additions.reserveCapacity(extracted.count)
        var knownDocuments = Set<DocumentIdentity>()
        for document in existing.documents {
            knownDocuments.insert(Self.identity(for: document))
        }
        for candidate in extracted {
            let identity = Self.identity(for: candidate)
            if knownDocuments.insert(identity).inserted {
                additions.append(DocumentWorkspaceDocument(attachment: candidate))
            }
        }

        guard existing.documents.count + additions.count <= Self.maximumDocumentsPerWorkspace else {
            throw DocumentWorkspaceError.documentLimitReached(Self.maximumDocumentsPerWorkspace)
        }

        let updated = DocumentWorkspace(
            id: existing.id,
            name: existing.name,
            createdAt: existing.createdAt,
            updatedAt: .now,
            documents: existing.documents + additions
        )
        try save(updated)
        if indexesInBackground { scheduleIndexing(of: updated.id) }
        return updated
    }

    func removeDocument(id documentID: UUID, from workspaceID: UUID) throws -> DocumentWorkspace {
        let existing = try readWorkspace(id: workspaceID)
        let updated = DocumentWorkspace(
            id: existing.id,
            name: existing.name,
            createdAt: existing.createdAt,
            updatedAt: .now,
            documents: existing.documents.filter { $0.id != documentID }
        )
        try save(updated)
        // Also drops the removed text's vectors from the cache.
        if indexesInBackground { scheduleIndexing(of: updated.id) }
        return updated
    }

    /// Deletes only the explicitly selected workspace's extracted-text archive.
    func removeWorkspace(id: UUID) throws {
        let url = archiveURL(for: id)
        guard fileManager.fileExists(atPath: url.path) else {
            throw DocumentWorkspaceError.workspaceNotFound
        }
        try validateArchiveFile(at: url)
        try fileManager.removeItem(at: url)
        let cacheURL = vectorCacheURL(for: id)
        if fileManager.fileExists(atPath: cacheURL.path) {
            do {
                try fileManager.removeItem(at: cacheURL)
            } catch {
                // The archive is already gone. A stale cache is ignored on load, so this is only logged.
                StoreDiagnostics.recordFailure(error, during: "Removing workspace vector cache")
            }
        }
        searchIndexCache.removeValue(forKey: id)
        indexingTasks.removeValue(forKey: id)?.cancel()
        runningIndexing.remove(id)
    }

    func readWorkspace(id: UUID) throws -> DocumentWorkspace {
        let url = archiveURL(for: id)
        try validateArchiveFile(at: url)
        let data = try Data(contentsOf: url, options: [.mappedIfSafe])
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let archive = try decoder.decode(Archive.self, from: data)
        guard archive.schemaVersion == Self.schemaVersion, archive.workspace.id == id else {
            throw DocumentWorkspaceError.invalidWorkspaceArchive(url.lastPathComponent)
        }
        try Self.validate(archive.workspace)
        return archive.workspace
    }

    private func save(_ workspace: DocumentWorkspace) throws {
        try Self.validate(workspace)
        try ensureRootDirectory()
        let archive = Archive(schemaVersion: Self.schemaVersion, workspace: workspace)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(archive)
        guard data.count <= Self.maximumWorkspaceBytes else {
            throw DocumentWorkspaceError.workspaceTooLarge
        }
        try data.write(to: archiveURL(for: workspace.id), options: [.atomic])
        searchIndexCache.removeValue(forKey: workspace.id)
    }

    private func validateArchiveFile(at url: URL) throws {
        try validateRootDirectory()
        let values: URLResourceValues
        do {
            values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        } catch {
            throw DocumentWorkspaceError.workspaceNotFound
        }
        guard values.isSymbolicLink != true,
              values.isRegularFile == true,
              let size = values.fileSize,
              size <= Self.maximumWorkspaceBytes
        else {
            throw DocumentWorkspaceError.invalidWorkspaceArchive(url.lastPathComponent)
        }
    }

    private func ensureRootDirectory() throws {
        if !fileManager.fileExists(atPath: rootURL.path) {
            try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
        }
        try validateRootDirectory()
    }

    private func validateRootDirectory() throws {
        let values: URLResourceValues
        do {
            values = try rootURL.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        } catch {
            throw DocumentWorkspaceError.storageUnavailable
        }
        guard values.isDirectory == true, values.isSymbolicLink != true else {
            throw DocumentWorkspaceError.storageUnavailable
        }
    }

    private func archiveURL(for id: UUID) -> URL {
        rootURL.appendingPathComponent("workspace-\(id.uuidString.lowercased()).json", isDirectory: false)
    }

    static func workspaceID(from fileName: String) -> UUID? {
        guard fileName.hasPrefix("workspace-"), fileName.hasSuffix(".json") else { return nil }
        let value = String(fileName.dropFirst("workspace-".count).dropLast(".json".count))
        return UUID(uuidString: value)
    }

    private static func normalizedWorkspaceName(_ name: String) -> String {
        name.unicodeScalars
            .filter { !CharacterSet.controlCharacters.contains($0) }
            .map(String.init)
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func validate(_ workspace: DocumentWorkspace) throws {
        guard !workspace.name.isEmpty, workspace.name.count <= 80,
              workspace.documents.count <= maximumDocumentsPerWorkspace,
              Set(workspace.documents.map(\.id)).count == workspace.documents.count
        else {
            throw DocumentWorkspaceError.invalidWorkspaceArchive(workspace.id.uuidString)
        }
        for document in workspace.documents {
            guard !document.fileName.isEmpty,
              document.segments.count <= LocalDocumentExtractionLimits.default.maximumTextCharacters,
                  document.segments.allSatisfy({ $0.text.count <= LocalDocumentExtractionLimits.default.maximumTextCharacters }),
                  document.segments.reduce(0, { $0 + $1.text.count }) <= LocalDocumentExtractionLimits.default.maximumTextCharacters
            else {
                throw DocumentWorkspaceError.invalidWorkspaceArchive(workspace.id.uuidString)
            }
        }
    }

    struct Chunk {
        let cacheID: String
        let document: DocumentWorkspaceDocument
        let segment: DocumentTextSegment
    }

    private static func identity(for document: DocumentWorkspaceDocument) -> DocumentIdentity {
        DocumentIdentity(
            fileName: document.fileName,
            format: document.format.rawValue,
            extractedText: document.segments.map(\.text).joined(separator: "\n\n")
        )
    }

    private static func identity(for attachment: DocumentAttachment) -> DocumentIdentity {
        DocumentIdentity(
            fileName: attachment.fileName,
            format: attachment.format.rawValue,
            extractedText: attachment.extractedText
        )
    }
}
