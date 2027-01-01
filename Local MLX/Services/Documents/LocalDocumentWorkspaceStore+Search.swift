import CryptoKit
import Foundation
import NaturalLanguage

/// On-device search: BM25 over shared words, fused with retrieval by meaning over every passage
/// when an embedding model for the language is already installed.
extension LocalDocumentWorkspaceStore {
    /// Returns search hits with the original page, line, or OCR-region reference.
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

        var index = searchIndex(for: workspace)
        let chunks = index.chunks
        guard !chunks.isEmpty else { return [] }

        var documentFrequency = [String: Int]()
        for tokens in index.tokenizedChunks {
            for term in Set(tokens) where terms.contains(term) {
                documentFrequency[term, default: 0] += 1
            }
        }
        let inverseFrequencies = Dictionary(terms.map { term in
            let frequency = Double(documentFrequency[term, default: 0])
            return (term, log(1 + (Double(chunks.count) - frequency + 0.5) / (frequency + 0.5)))
        }, uniquingKeysWith: { first, _ in first })
        // What a passage of average length holding every query word once would score.
        let fullScore = inverseFrequencies.values.reduce(0, +)

        let lexical: [(position: Int, score: Double)] = chunks.indices.compactMap { position in
            let tokens = index.tokenizedChunks[position]
            var frequencies = [String: Int]()
            for token in tokens where terms.contains(token) {
                frequencies[token, default: 0] += 1
            }
            guard !frequencies.isEmpty else { return nil }

            let length = Double(tokens.count)
            let score = frequencies.reduce(0.0) { partial, item in
                let frequency = Double(item.value)
                let denominator = frequency + 1.2 * (0.25 + 0.75 * length / index.averageLength)
                return partial + inverseFrequencies[item.key, default: 0] * (frequency * 2.2 / denominator)
            }
            return (position, score)
        }
        .sorted { $0.score == $1.score ? $0.position < $1.position : $0.score > $1.score }

        var semantic = [Int]()
        if let queryText, let query = queryVector(for: queryText) {
            // Passages sharing words are read first, then the others in document order.
            let order = lexical.map(\.position) + Array(chunks.indices)
            let progress = embedPassages(order, of: &index, windowLimit: Self.maximumWindowsPerSearch)
            searchIndexCache[workspace.id] = index
            if progress.added > 0 {
                saveVectorCache(index.vectors, for: workspace.id)
            }
            if progress.hasMore, indexesInBackground {
                scheduleIndexing(of: workspace.id)
            }
            semantic = semanticRanking(of: index, query: query)
        }

        var lexicalRanks = [Int: Int]()
        var lexicalScores = [Int: Double]()
        for (offset, entry) in lexical.enumerated() {
            lexicalRanks[entry.position] = offset + 1
            lexicalScores[entry.position] = entry.score
        }
        let semanticRanks = Dictionary(
            semantic.enumerated().map { ($0.element, $0.offset + 1) }, uniquingKeysWith: min
        )

        let ranked = Set(lexicalRanks.keys).union(semanticRanks.keys)
            .map { position in
                (
                    position: position,
                    score: DocumentRetrieval.fusedScore(
                        coverage: fullScore > 0 ? lexicalScores[position, default: 0] / fullScore : 0,
                        lexicalRank: lexicalRanks[position],
                        semanticRank: semanticRanks[position]
                    )
                )
            }
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                let left = lexicalScores[lhs.position, default: 0]
                let right = lexicalScores[rhs.position, default: 0]
                return left == right ? lhs.position < rhs.position : left > right
            }

        return ranked.prefix(min(maximumResults, 20)).map { entry in
            let chunk = chunks[entry.position]
            return DocumentWorkspaceSearchHit(
                workspaceID: workspace.id,
                documentID: chunk.document.id,
                fileName: chunk.document.fileName,
                format: chunk.document.format,
                segment: chunk.segment,
                isTruncated: chunk.document.isTruncated,
                relevanceScore: entry.score
            )
        }
    }

    /// The words and vectors of a workspace, rebuilt after each change. Vectors are keyed by the
    /// passage's text, so unchanged documents are not read again.
    func searchIndex(for workspace: DocumentWorkspace) -> CachedSearchIndex {
        if let cached = searchIndexCache[workspace.id], cached.updatedAt == workspace.updatedAt {
            return cached
        }
        let chunks = workspace.documents.flatMap(Self.chunks(in:))
        let tokenizedChunks = chunks.map { Self.tokens(in: $0.segment.text) }
        let averageLength = chunks.isEmpty
            ? 1.0
            : max(1, Double(tokenizedChunks.map(\.count).reduce(0, +)) / Double(chunks.count))

        let stored = loadVectorCache(for: workspace.id)
        let validIDs = Set(chunks.map(\.cacheID))
        let vectors = stored.filter { id, entry in
            validIDs.contains(id) && embedding.model(for: NLLanguage(rawValue: entry.language)) == entry.model
        }
        // Vectors of removed text do not stay on disk.
        if vectors.count != stored.count {
            saveVectorCache(vectors, for: workspace.id)
        }

        let built = CachedSearchIndex(
            updatedAt: workspace.updatedAt,
            chunks: chunks,
            tokenizedChunks: tokenizedChunks,
            averageLength: averageLength,
            vectors: vectors
        )
        searchIndexCache[workspace.id] = built
        return built
    }

    /// Reads passages that have no vector yet, in the given order, up to about `windowLimit`
    /// model calls. `hasMore` tells whether some are still waiting.
    private func embedPassages(
        _ order: [Int],
        of index: inout CachedSearchIndex,
        windowLimit: Int
    ) -> (added: Int, hasMore: Bool) {
        var storedBytes = index.vectors.values.reduce(0) { $0 + $1.values.count }
        var windowsRead = 0
        var added = 0
        for position in order {
            let chunk = index.chunks[position]
            guard index.vectors[chunk.cacheID] == nil, !index.unreadable.contains(chunk.cacheID) else { continue }
            // Past this size the remaining passages are found by their words only.
            guard storedBytes < Self.maximumVectorBytes else { return (added, false) }
            guard windowsRead < windowLimit else { return (added, true) }

            guard let language = NLLanguageRecognizer.dominantLanguage(for: chunk.segment.text),
                  let model = embedding.model(for: language)
            else {
                index.unreadable.insert(chunk.cacheID)
                continue
            }
            var values = Data()
            for window in DocumentRetrieval.windows(in: chunk.segment.text) {
                windowsRead += 1
                guard let vector = embedding.vector(for: window, language: language) else { continue }
                values.append(contentsOf: DocumentRetrieval.quantized(vector).map { UInt8(bitPattern: $0) })
            }
            guard !values.isEmpty else {
                index.unreadable.insert(chunk.cacheID)
                continue
            }
            index.vectors[chunk.cacheID] = DocumentPassageVectors(
                language: language.rawValue,
                model: model,
                values: values
            )
            storedBytes += values.count
            added += 1
        }
        return (added, false)
    }

    private func queryVector(for text: String) -> (model: String, values: [Int8])? {
        guard let language = NLLanguageRecognizer.dominantLanguage(for: text),
              let model = embedding.model(for: language),
              let vector = embedding.vector(for: text, language: language)
        else { return nil }
        let values = DocumentRetrieval.quantized(vector)
        return values.isEmpty ? nil : (model, values)
    }

    /// The closest passages in meaning. Only those closer than the workspace's average count:
    /// the rest of a small workspace is not a result just because it was compared.
    private func semanticRanking(
        of index: CachedSearchIndex,
        query: (model: String, values: [Int8])
    ) -> [Int] {
        let scored: [(position: Int, similarity: Double)] = index.chunks.indices.compactMap { position in
            guard let entry = index.vectors[index.chunks[position].cacheID],
                  entry.model == query.model,
                  let similarity = DocumentRetrieval.similarity(query: query.values, passage: entry.values)
            else { return nil }
            return (position, similarity)
        }
        guard !scored.isEmpty else { return [] }
        let average = scored.reduce(0) { $0 + $1.similarity } / Double(scored.count)
        return scored
            .filter { $0.similarity >= average }
            .sorted { $0.similarity == $1.similarity ? $0.position < $1.position : $0.similarity > $1.similarity }
            .prefix(Self.maximumSemanticCandidates)
            .map(\.position)
    }

    /// Reads the passages of a workspace ahead of the next search, replacing any earlier pass.
    func scheduleIndexing(of workspaceID: UUID) {
        indexingTasks[workspaceID]?.cancel()
        runningIndexing.insert(workspaceID)
        indexingTasks[workspaceID] = Task(priority: .utility) {
            await indexRemainingPassages(of: workspaceID)
            // A cancelled pass was replaced: the flag belongs to its successor.
            if !Task.isCancelled { runningIndexing.remove(workspaceID) }
        }
    }

    /// Returns once the background pass over a workspace has ended.
    func waitForIndexing(of workspaceID: UUID) async {
        await indexingTasks[workspaceID]?.value
    }

    /// Works in small batches and yields between them, so searches and imports are not held up.
    private func indexRemainingPassages(of workspaceID: UUID) async {
        guard !Task.isCancelled, let workspace = try? readWorkspace(id: workspaceID) else { return }
        _ = searchIndex(for: workspace)
        var unsaved = 0
        while !Task.isCancelled {
            // A change or a removal drops the cached index, which ends this pass.
            guard var index = searchIndexCache[workspaceID], index.updatedAt == workspace.updatedAt else { return }
            let progress = embedPassages(Array(index.chunks.indices), of: &index, windowLimit: 16)
            searchIndexCache[workspaceID] = index
            unsaved += progress.added
            if unsaved > 0, !progress.hasMore || unsaved >= 500 {
                saveVectorCache(index.vectors, for: workspaceID)
                unsaved = 0
            }
            guard progress.hasMore else { return }
            await Task.yield()
        }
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

        let documentsByID = Dictionary(workspace.documents.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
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

    static func chunks(in document: DocumentWorkspaceDocument) -> [Chunk] {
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

    func vectorCacheURL(for workspaceID: UUID) -> URL {
        rootURL.appendingPathComponent("vectors-\(workspaceID.uuidString.lowercased()).json")
    }

    private func loadVectorCache(for workspaceID: UUID) -> [String: DocumentPassageVectors] {
        let url = vectorCacheURL(for: workspaceID)
        guard fileManager.fileExists(atPath: url.path) else { return [:] }
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            // A cache written by an earlier version is rebuilt without reporting a failure.
            guard try decoder.decode(VectorCacheHeader.self, from: data).schemaVersion == Self.vectorCacheVersion
            else { return [:] }
            return try decoder.decode(VectorCacheArchive.self, from: data).vectors
        } catch {
            // An unreadable cache is rebuilt from the archive, so search still works without it.
            StoreDiagnostics.recordFailure(error, during: "Reading workspace vector cache")
            return [:]
        }
    }

    private func saveVectorCache(_ vectors: [String: DocumentPassageVectors], for workspaceID: UUID) {
        let archive = VectorCacheArchive(schemaVersion: Self.vectorCacheVersion, vectors: vectors)
        do {
            let data = try JSONEncoder().encode(archive)
            try data.write(to: vectorCacheURL(for: workspaceID), options: [.atomic])
        } catch {
            // The cache is an optimisation. Search falls back to computing vectors again.
            StoreDiagnostics.recordFailure(error, during: "Writing workspace vector cache")
        }
    }

    /// The words used to index and to search: without case, accents or a plural `s`, and split
    /// by the system so that languages written without spaces are searchable too.
    static func tokens(in text: String) -> [String] {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = folded
        return tokenizer.tokens(for: folded.startIndex..<folded.endIndex).flatMap { range in
            folded[range].split(whereSeparator: { !$0.isLetter && !$0.isNumber }).compactMap { part in
                // One Latin letter says nothing; one ideogram is a word.
                guard part.count > 1 || part.unicodeScalars.contains(where: { $0.value >= 0x2E80 }) else { return nil }
                if part.count > 3, part.hasSuffix("s"), !part.hasSuffix("ss") {
                    return String(part.dropLast())
                }
                return String(part)
            }
        }
    }

    private static func countLineBreaks(in slice: ArraySlice<Character>) -> Int {
        slice.reduce(into: 0) { count, character in
            if character == "\n" || character == "\r" || character == "\r\n" {
                count += 1
            }
        }
    }
}
