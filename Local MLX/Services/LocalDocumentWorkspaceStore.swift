import CryptoKit
import Foundation
import NaturalLanguage

/// A persistent, local-only collection of extracted document text.
/// Original file URLs and file contents are never sent to a service.
actor LocalDocumentWorkspaceStore {
    static let shared = LocalDocumentWorkspaceStore()

    static let maximumWorkspaces = 50
    static let maximumDocumentsPerWorkspace = 100
    static let maximumFilesPerImport = 25
    static let maximumWorkspaceBytes = 20 * 1_024 * 1_024

    private struct Archive: Codable {
        let schemaVersion: Int
        let workspace: DocumentWorkspace
    }

    private struct VectorCacheArchive: Codable {
        let schemaVersion: Int
        let workspaceUpdatedAt: Date
        let vectors: [String: [Double]]
    }

    private struct DocumentIdentity: Hashable {
        let fileName: String
        let format: String
        let extractedText: String
    }

    private struct CachedSearchIndex {
        let updatedAt: Date
        let chunks: [Chunk]
        let tokenizedChunks: [[String]]
        let averageLength: Double
        var chunkVectors: [String: [Double]] = [:]
    }

    private static let schemaVersion = 1
    private let fileManager: FileManager
    private let rootURL: URL
    private let extractor: LocalDocumentExtractor
    private var searchIndexCache: [UUID: CachedSearchIndex] = [:]
    private var embeddingCache: [NLLanguage: NLEmbedding] = [:]

    init(
        rootURL: URL? = nil,
        fileManager: FileManager = .default,
        extractor: LocalDocumentExtractor = LocalDocumentExtractor()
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
    }

    func workspaces() throws -> [DocumentWorkspace] {
        guard fileManager.fileExists(atPath: rootURL.path) else { return [] }
        try validateRootDirectory()

        let urls = try fileManager.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )

        return try urls.compactMap { url in
            guard let id = Self.workspaceID(from: url.lastPathComponent) else { return nil }
            return try readWorkspace(id: id)
        }
        .sorted { $0.updatedAt > $1.updatedAt }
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
    }

    /// Returns lexical search hits with the original page, line, or OCR-region reference.
    func search(
        in workspaceID: UUID,
        query: String,
        maximumResults: Int = 6
    ) throws -> [DocumentWorkspaceSearchHit] {
        let terms = Set(Self.tokens(in: query))
        guard !terms.isEmpty, maximumResults > 0 else { return [] }

        let workspace = try readWorkspace(id: workspaceID)
        return search(in: workspace, terms: terms, queryText: query, maximumResults: maximumResults)
    }

    private func search(
        in workspace: DocumentWorkspace,
        terms: Set<String>,
        queryText: String? = nil,
        maximumResults: Int
    ) -> [DocumentWorkspaceSearchHit] {
        guard !terms.isEmpty, maximumResults > 0 else { return [] }

        let index: CachedSearchIndex
        if let cached = searchIndexCache[workspace.id], cached.updatedAt == workspace.updatedAt {
            index = cached
        } else {
            let chunks = workspace.documents.flatMap(Self.chunks(in:))
            let tokenizedChunks = chunks.map { Self.tokens(in: $0.segment.text) }
            let averageLength = chunks.isEmpty
                ? 1.0
                : max(1, Double(tokenizedChunks.map(\.count).reduce(0, +)) / Double(chunks.count))
            let persistedVectors = loadVectorCache(for: workspace.id, expectedUpdatedAt: workspace.updatedAt)
            let built = CachedSearchIndex(
                updatedAt: workspace.updatedAt,
                chunks: chunks,
                tokenizedChunks: tokenizedChunks,
                averageLength: averageLength,
                chunkVectors: persistedVectors
            )
            searchIndexCache[workspace.id] = built
            index = built
        }

        let chunks = index.chunks
        guard !chunks.isEmpty else { return [] }
        let tokenizedChunks = index.tokenizedChunks
        let averageLength = index.averageLength

        var documentFrequency = [String: Int]()
        for tokens in tokenizedChunks {
            for term in Set(tokens) where terms.contains(term) {
                documentFrequency[term, default: 0] += 1
            }
        }

        var scoredEntries: [(hit: DocumentWorkspaceSearchHit, cacheID: String)] = chunks.enumerated().compactMap { chunkIndex, chunk in
            let tokens = tokenizedChunks[chunkIndex]
            guard !tokens.isEmpty else { return nil }
            var frequencies = [String: Int]()
            for token in tokens where terms.contains(token) {
                frequencies[token, default: 0] += 1
            }
            guard !frequencies.isEmpty else { return nil }

            let length = Double(tokens.count)
            let bm25Score = frequencies.reduce(0.0) { partial, item in
                let term = item.key
                let frequency = Double(item.value)
                let documentCount = Double(chunks.count)
                let frequencyInCorpus = Double(documentFrequency[term, default: 0])
                let inverseFrequency = log(1 + (documentCount - frequencyInCorpus + 0.5) / (frequencyInCorpus + 0.5))
                let denominator = frequency + 1.2 * (0.25 + 0.75 * length / averageLength)
                return partial + inverseFrequency * (frequency * 2.2 / denominator)
            }

            let hit = DocumentWorkspaceSearchHit(
                workspaceID: workspace.id,
                documentID: chunk.document.id,
                fileName: chunk.document.fileName,
                format: chunk.document.format,
                segment: chunk.segment,
                isTruncated: chunk.document.isTruncated,
                relevanceScore: bm25Score
            )
            return (hit, chunk.cacheID)
        }
        .sorted { $0.hit.relevanceScore > $1.hit.relevanceScore }

        // Hybrid re-ranking on top candidates using cached on-device Apple NaturalLanguage sentence embeddings when available.
        if let queryText,
           !queryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let (language, embedding) = sentenceEmbedding(for: queryText),
           let queryVector = embedding.vector(for: queryText) {
            var mutableIndex = index
            let candidateCount = min(scoredEntries.count, 24)
            var includedCacheIDs = Set<String>()
            for idx in 0..<candidateCount {
                let entry = scoredEntries[idx]
                let hit = entry.hit
                includedCacheIDs.insert(entry.cacheID)
                let vectorKey = "\(language.rawValue)|\(entry.cacheID)"
                let chunkVector: [Double]?
                if let cachedVec = mutableIndex.chunkVectors[vectorKey] {
                    chunkVector = cachedVec
                } else if let computedVec = embedding.vector(for: hit.segment.text) {
                    mutableIndex.chunkVectors[vectorKey] = computedVec
                    chunkVector = computedVec
                } else {
                    chunkVector = nil
                }

                let similarity = chunkVector.map { Self.cosineSimilarity(queryVector, $0) } ?? 0
                let boosted = Self.hybridScore(
                    bm25Score: hit.relevanceScore,
                    semanticSimilarity: similarity
                )
                scoredEntries[idx].hit = DocumentWorkspaceSearchHit(
                    workspaceID: hit.workspaceID,
                    documentID: hit.documentID,
                    fileName: hit.fileName,
                    format: hit.format,
                    segment: hit.segment,
                    isTruncated: hit.isTruncated,
                    relevanceScore: boosted
                )
            }

            // Semantic fallback when lexical BM25 finds fewer than `maximumResults` hits.
            if scoredEntries.count < maximumResults {
                var scanned = 0
                for chunk in chunks where scanned < 64 {
                    guard !includedCacheIDs.contains(chunk.cacheID) else { continue }
                    scanned += 1
                    let vectorKey = "\(language.rawValue)|\(chunk.cacheID)"
                    let chunkVector: [Double]?
                    if let cachedVec = mutableIndex.chunkVectors[vectorKey] {
                        chunkVector = cachedVec
                    } else if let computedVec = embedding.vector(for: chunk.segment.text) {
                        mutableIndex.chunkVectors[vectorKey] = computedVec
                        chunkVector = computedVec
                    } else {
                        chunkVector = nil
                    }
                    guard let chunkVector else { continue }
                    let similarity = Self.cosineSimilarity(queryVector, chunkVector)
                    guard similarity >= 0.35 else { continue }
                    let hit = DocumentWorkspaceSearchHit(
                        workspaceID: workspace.id,
                        documentID: chunk.document.id,
                        fileName: chunk.document.fileName,
                        format: chunk.document.format,
                        segment: chunk.segment,
                        isTruncated: chunk.document.isTruncated,
                        relevanceScore: Self.hybridScore(bm25Score: 0, semanticSimilarity: similarity)
                    )
                    scoredEntries.append((hit, chunk.cacheID))
                }
            }

            let validCacheIDs = Set(chunks.map(\.cacheID))
            mutableIndex.chunkVectors = mutableIndex.chunkVectors.filter { key, _ in
                guard let separator = key.firstIndex(of: "|") else { return false }
                let chunkID = String(key[key.index(after: separator)...])
                return validCacheIDs.contains(chunkID)
            }
            searchIndexCache[workspace.id] = mutableIndex
            if mutableIndex.chunkVectors != index.chunkVectors {
                saveVectorCache(mutableIndex.chunkVectors, for: workspace.id, updatedAt: workspace.updatedAt)
            }
            scoredEntries.sort { $0.hit.relevanceScore > $1.hit.relevanceScore }
        }

        return Array(scoredEntries.prefix(min(maximumResults, 20)).map(\.hit))
    }

    nonisolated static func hybridScore(bm25Score: Double, semanticSimilarity: Double?) -> Double {
        let clampedSemantic = max(0, min(semanticSimilarity ?? 0, 1))
        return bm25Score + clampedSemantic * 2.5
    }

    nonisolated static func cosineSimilarity(_ lhs: [Double], _ rhs: [Double]) -> Double {
        guard lhs.count == rhs.count, !lhs.isEmpty else { return 0 }
        var dot = 0.0
        var normA = 0.0
        var normB = 0.0
        for i in 0..<lhs.count {
            let a = lhs[i]
            let b = rhs[i]
            dot += a * b
            normA += a * a
            normB += b * b
        }
        let denom = sqrt(normA) * sqrt(normB)
        guard denom > 0, denom.isFinite else { return 0 }
        return max(0, min(dot / denom, 1))
    }

    private func sentenceEmbedding(for text: String) -> (NLLanguage, NLEmbedding)? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        let preferred = recognizer.dominantLanguage ?? .english
        if let cached = embeddingCache[preferred] {
            return (preferred, cached)
        }
        if let embedding = NLEmbedding.sentenceEmbedding(for: preferred) {
            embeddingCache[preferred] = embedding
            return (preferred, embedding)
        }
        if preferred != .english {
            if let cachedEnglish = embeddingCache[.english] {
                return (.english, cachedEnglish)
            }
            if let fallback = NLEmbedding.sentenceEmbedding(for: .english) {
                embeddingCache[.english] = fallback
                return (.english, fallback)
            }
        }
        return nil
    }

    /// Groups search hits into attachments accepted by DocumentPromptBuilder.
    /// Its prompt wrapper marks excerpts as untrusted and asks the model to cite exact labels.
    func retrievedAttachments(
        in workspaceID: UUID,
        query: String,
        maximumResults: Int = 6
    ) throws -> [DocumentAttachment] {
        let terms = Set(Self.tokens(in: query))
        guard !terms.isEmpty, maximumResults > 0 else { return [] }

        let workspace = try readWorkspace(id: workspaceID)
        let hits = search(in: workspace, terms: terms, queryText: query, maximumResults: maximumResults)
        guard !hits.isEmpty else { return [] }

        let documentsByID = Dictionary(uniqueKeysWithValues: workspace.documents.map { ($0.id, $0) })
        var orderedIDs = [UUID]()
        var segmentsByID = [UUID: [DocumentTextSegment]]()
        for hit in hits {
            if segmentsByID[hit.documentID] == nil {
                orderedIDs.append(hit.documentID)
                segmentsByID[hit.documentID] = []
            }
            segmentsByID[hit.documentID, default: []].append(hit.segment)
        }

        return orderedIDs.compactMap { id in
            guard let document = documentsByID[id], let segments = segmentsByID[id] else { return nil }
            return DocumentAttachment(
                id: document.id,
                fileName: document.fileName,
                format: document.format,
                segments: segments,
                isTruncated: document.isTruncated
            )
        }
    }

    private func readWorkspace(id: UUID) throws -> DocumentWorkspace {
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

    private static func workspaceID(from fileName: String) -> UUID? {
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

    private struct Chunk {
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

    private static func chunks(in document: DocumentWorkspaceDocument) -> [Chunk] {
        var nextChunkIndex = 0
        return document.segments.flatMap { segment -> [Chunk] in
            let characters = Array(segment.text)
            guard !characters.isEmpty else { return [Chunk]() }
            var result = [Chunk]()
            var start = 0
            var previousStart = 0
            var lineOffset = 0
            let chunkSize = 1_000
            let overlap = 160

            while start < characters.count {
                if start > previousStart {
                    lineOffset += countLineBreaks(in: characters[previousStart..<start])
                    previousStart = start
                }

                var end = min(start + chunkSize, characters.count)
                if end < characters.count {
                    if let structural = preferredStructuralBoundary(in: characters, start: start, end: end, minLength: chunkSize / 2) {
                        end = structural
                    } else {
                        let preferredBoundary = max(start + chunkSize * 3 / 4, start + 1)
                        if let boundary = (preferredBoundary..<end).last(where: { characters[$0].isWhitespace }) {
                            end = boundary
                        }
                    }
                }
                guard end > start else { break }

                let text = String(characters[start..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    let lineEndOffset = lineOffset + countLineBreaks(in: characters[start..<end])
                    let source = DocumentSourceReference(
                        fileName: segment.source.fileName,
                        pageNumber: segment.source.pageNumber,
                        lineStart: segment.source.lineStart.map { $0 + lineOffset },
                        lineEnd: segment.source.lineStart.map { max($0 + lineOffset, $0 + lineEndOffset) },
                        imageRegion: segment.source.imageRegion
                    )
                    let digestHex = SHA256.hash(data: Data(text.utf8))
                        .prefix(8)
                        .map { String(format: "%02x", $0) }
                        .joined()
                    let cacheID = "\(document.id.uuidString)|\(nextChunkIndex)|\(digestHex)"
                    nextChunkIndex += 1
                    result.append(Chunk(
                        cacheID: cacheID,
                        document: document,
                        segment: DocumentTextSegment(text: text, source: source)
                    ))
                }

                if end == characters.count { break }
                start = max(start + 1, end - overlap)
            }
            return result
        }
    }

    private static func preferredStructuralBoundary(
        in characters: [Character],
        start: Int,
        end: Int,
        minLength: Int
    ) -> Int? {
        let searchStart = min(start + minLength, end)
        guard searchStart < end else { return nil }
        let slice = String(characters[searchStart..<end])
        let markers = [
            "\n# ", "\n## ", "\n### ", "\n```",
            "\nfunc ", "\nstruct ", "\nclass ", "\nactor ", "\nenum ", "\ndef ", "\nexport "
        ]
        var bestOffset: Int?
        for marker in markers {
            if let range = slice.range(of: marker, options: .backwards) {
                let charOffset = slice.distance(from: slice.startIndex, to: range.lowerBound)
                if let current = bestOffset {
                    bestOffset = max(current, charOffset)
                } else {
                    bestOffset = charOffset
                }
            }
        }
        guard let bestOffset, bestOffset > 0 else { return nil }
        return searchStart + bestOffset
    }

    private func vectorCacheURL(for workspaceID: UUID) -> URL {
        rootURL.appendingPathComponent("vectors-\(workspaceID.uuidString.lowercased()).json")
    }

    private func loadVectorCache(for workspaceID: UUID, expectedUpdatedAt: Date) -> [String: [Double]] {
        let url = vectorCacheURL(for: workspaceID)
        guard fileManager.fileExists(atPath: url.path) else { return [:] }
        let archive: VectorCacheArchive
        do {
            archive = try JSONDecoder().decode(VectorCacheArchive.self, from: Data(contentsOf: url))
        } catch {
            // An unreadable cache is rebuilt from the archive, so search still works without it.
            StoreDiagnostics.recordFailure(error, during: "Reading workspace vector cache")
            return [:]
        }
        guard archive.schemaVersion == Self.schemaVersion,
              abs(archive.workspaceUpdatedAt.timeIntervalSince(expectedUpdatedAt)) < 0.001
        else { return [:] }
        return archive.vectors
    }

    private func saveVectorCache(_ vectors: [String: [Double]], for workspaceID: UUID, updatedAt: Date) {
        let archive = VectorCacheArchive(
            schemaVersion: Self.schemaVersion,
            workspaceUpdatedAt: updatedAt,
            vectors: vectors
        )
        do {
            let data = try JSONEncoder().encode(archive)
            try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
            try data.write(to: vectorCacheURL(for: workspaceID), options: [.atomic])
        } catch {
            // The cache is an optimisation. Search falls back to computing vectors again.
            StoreDiagnostics.recordFailure(error, during: "Writing workspace vector cache")
        }
    }

    private static func tokens(in text: String) -> [String] {
        text.lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
            .filter { $0.count > 1 }
    }

    private static func countLineBreaks(in slice: ArraySlice<Character>) -> Int {
        slice.reduce(into: 0) { count, character in
            if character == "\n" || character == "\r" || character == "\r\n" {
                count += 1
            }
        }
    }
}

nonisolated struct DocumentWorkspace: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    var name: String
    let createdAt: Date
    var updatedAt: Date
    var documents: [DocumentWorkspaceDocument]

    init(
        id: UUID = UUID(),
        name: String,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        documents: [DocumentWorkspaceDocument] = []
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.documents = documents
    }
}

nonisolated struct DocumentWorkspaceDocument: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let fileName: String
    let format: DocumentAttachmentFormat
    let addedAt: Date
    let segments: [DocumentTextSegment]
    let isTruncated: Bool

    init(
        id: UUID = UUID(),
        fileName: String,
        format: DocumentAttachmentFormat,
        addedAt: Date = .now,
        segments: [DocumentTextSegment],
        isTruncated: Bool
    ) {
        self.id = id
        self.fileName = fileName
        self.format = format
        self.addedAt = addedAt
        self.segments = segments
        self.isTruncated = isTruncated
    }

    init(attachment: DocumentAttachment) {
        self.init(
            id: attachment.id,
            fileName: attachment.fileName,
            format: attachment.format,
            segments: attachment.segments,
            isTruncated: attachment.isTruncated
        )
    }

    var attachment: DocumentAttachment {
        DocumentAttachment(
            id: id,
            fileName: fileName,
            format: format,
            segments: segments,
            isTruncated: isTruncated
        )
    }
}

nonisolated struct DocumentWorkspaceSearchHit: Equatable, Identifiable, Sendable {
    let workspaceID: UUID
    let documentID: UUID
    let fileName: String
    let format: DocumentAttachmentFormat
    let segment: DocumentTextSegment
    let isTruncated: Bool
    let relevanceScore: Double

    var id: String { "\(documentID.uuidString)-\(segment.id.uuidString)" }
    var sourceLabel: String { segment.source.label }
}

nonisolated enum DocumentWorkspaceError: Error, LocalizedError, Equatable, Sendable {
    case emptyName
    case nameTooLong
    case noFilesSelected
    case importLimitReached(Int)
    case documentLimitReached(Int)
    case workspaceLimitReached(Int)
    case workspaceNotFound
    case workspaceTooLarge
    case storageUnavailable
    case invalidWorkspaceArchive(String)

    var errorDescription: String? {
        switch self {
        case .emptyName:
            String(localized: "Enter a name for this document workspace.")
        case .nameTooLong:
            String(localized: "Workspace names can contain up to 80 characters.")
        case .noFilesSelected:
            String(localized: "Choose at least one document to add.")
        case .importLimitReached(let limit):
            String(localized: "Add up to \(limit) files at a time.")
        case .documentLimitReached(let limit):
            String(localized: "A workspace can contain up to \(limit) documents.")
        case .workspaceLimitReached(let limit):
            String(localized: "You can create up to \(limit) document workspaces.")
        case .workspaceNotFound:
            String(localized: "This document workspace could not be found.")
        case .workspaceTooLarge:
            String(localized: "This workspace is too large to save safely.")
        case .storageUnavailable:
            String(localized: "Local document workspace storage is unavailable.")
        case .invalidWorkspaceArchive(let name):
            String(localized: "The saved workspace \(name) is invalid. Its file was left untouched.")
        }
    }
}
