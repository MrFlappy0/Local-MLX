import Foundation
import NaturalLanguage

/// Turns a short passage into a vector. Vectors of different models are never compared.
nonisolated protocol DocumentEmbedding: Sendable {
    /// The installed model that reads this language, or nil.
    func model(for language: NLLanguage) -> String?
    /// The vector of a passage, from the model of its language.
    func vector(for text: String, language: NLLanguage) -> [Float]?
}

/// Apple's contextual embeddings, only when their assets are already on the device: this type
/// never asks the system to download them. One model reads all Latin-script languages, so a
/// question can find a passage written in another of them.
nonisolated final class AppleDocumentEmbedding: DocumentEmbedding, @unchecked Sendable {
    // The lock guards both caches and the models, which are not Sendable.
    private let lock = NSLock()
    private var loadedModels: [String: NLContextualEmbedding] = [:]
    private var identifiers: [NLLanguage: String] = [:]

    func model(for language: NLLanguage) -> String? {
        lock.withLock { loadedModel(for: language)?.identifier }
    }

    func vector(for text: String, language: NLLanguage) -> [Float]? {
        lock.withLock {
            guard let model = loadedModel(for: language)?.model,
                  let result = try? model.embeddingResult(for: text, language: language)
            else { return nil }
            // The passage vector is the mean of its token vectors.
            var sum = [Double](repeating: 0, count: model.dimension)
            var count = 0
            result.enumerateTokenVectors(in: text.startIndex..<text.endIndex) { token, _ in
                for index in 0..<min(sum.count, token.count) {
                    sum[index] += token[index]
                }
                count += 1
                return true
            }
            guard count > 0 else { return nil }
            return sum.map { Float($0 / Double(count)) }
        }
    }

    /// Call only while holding the lock.
    private func loadedModel(for language: NLLanguage) -> (identifier: String, model: NLContextualEmbedding)? {
        if let identifier = identifiers[language], let model = loadedModels[identifier] {
            return (identifier, model)
        }
        guard let candidate = NLContextualEmbedding(language: language),
              candidate.hasAvailableAssets
        else { return nil }
        let identifier = "\(candidate.modelIdentifier).\(candidate.revision)"
        if let model = loadedModels[identifier] {
            identifiers[language] = identifier
            return (identifier, model)
        }
        do {
            try candidate.load()
        } catch {
            StoreDiagnostics.recordFailure(error, during: "Loading a document embedding model")
            return nil
        }
        loadedModels[identifier] = candidate
        identifiers[language] = identifier
        return (identifier, candidate)
    }
}

/// The cached vectors of one passage.
nonisolated struct DocumentPassageVectors: Codable, Equatable, Sendable {
    let language: String
    let model: String
    /// One signed byte per dimension, for each window of the passage, one after the other.
    let values: Data
}

/// The arithmetic of passage retrieval, kept apart from the store so it can be checked alone.
nonisolated enum DocumentRetrieval {
    /// The models read 256 tokens at most; these sizes stay under it.
    static let windowCharacters = 500
    static let denseWindowCharacters = 240

    /// Cuts a passage into pieces a model can read whole, preferably between words or sentences.
    static func windows(in text: String) -> [String] {
        let characters = Array(text)
        // Scripts written with ideographs or syllables use about one token per character.
        let denseScalars = text.unicodeScalars.lazy.filter { (0x2E80...0xD7AF).contains($0.value) }.count
        let limit = denseScalars * 4 > text.unicodeScalars.count ? denseWindowCharacters : windowCharacters

        var windows = [String]()
        var start = 0
        while start < characters.count {
            let remaining = characters.count - start
            var end = characters.count
            if remaining > limit {
                // Halve what is left rather than leaving a few words alone at the end.
                end = start + min(limit, (remaining + 1) / 2)
                let earliest = start + (end - start) / 2
                if let boundary = (earliest..<end).last(where: {
                    characters[$0].isWhitespace || "。！？".contains(characters[$0])
                }) {
                    end = boundary + 1
                }
            }
            let window = String(characters[start..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !window.isEmpty { windows.append(window) }
            start = end
        }
        return windows
    }

    /// Scales a vector to signed bytes. Cosine similarity ignores the scale, and the cache is
    /// four times smaller than with `Float`.
    static func quantized(_ vector: [Float]) -> [Int8] {
        guard vector.allSatisfy(\.isFinite) else { return [] }
        let peak = vector.reduce(Float(0)) { max($0, abs($1)) }
        guard peak > 0 else { return [] }
        return vector.map { Int8(($0 / peak * 127).rounded()) }
    }

    /// The cosine similarity between the query and the closest window of a passage.
    static func similarity(query: [Int8], passage: Data) -> Double? {
        let dimension = query.count
        guard dimension > 0, !passage.isEmpty, passage.count % dimension == 0 else { return nil }
        let queryNorm = query.reduce(0) { $0 + Int($1) * Int($1) }
        guard queryNorm > 0 else { return nil }

        return passage.withUnsafeBytes { raw -> Double? in
            query.withUnsafeBufferPointer { query -> Double? in
                let values = raw.bindMemory(to: Int8.self)
                var best: Double?
                for start in stride(from: 0, to: values.count, by: dimension) {
                    var dot = 0
                    var norm = 0
                    for index in 0..<dimension {
                        let value = Int(values[start + index])
                        dot &+= value &* Int(query[index])
                        norm &+= value &* value
                    }
                    guard norm > 0 else { continue }
                    let cosine = Double(dot) / (Double(queryNorm) * Double(norm)).squareRoot()
                    best = max(best ?? cosine, cosine)
                }
                return best
            }
        }
    }

    /// Weighted reciprocal rank fusion of the two rankings (ranks start at 1).
    ///
    /// `coverage` is the share of the query's rare words the passage holds, so that a passage
    /// sharing only common words with the question does not outrank one close in meaning.
    static func fusedScore(coverage: Double, lexicalRank: Int?, semanticRank: Int?) -> Double {
        let lexical = lexicalRank.map { max(0, min(coverage, 1)) / Double(60 + $0) } ?? 0
        let semantic = semanticRank.map { 0.5 / Double(60 + $0) } ?? 0
        return lexical + semantic
    }
}
