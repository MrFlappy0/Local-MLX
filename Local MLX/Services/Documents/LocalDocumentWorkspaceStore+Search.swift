import CryptoKit
import Foundation
import NaturalLanguage

/// On-device search: BM25 ranking, re-ranked with Apple sentence embeddings when available.
extension LocalDocumentWorkspaceStore {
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
