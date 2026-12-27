import Foundation
import NaturalLanguage

/// Picks the facts worth giving to the model for one message, so memory can grow
/// without crowding the chat with unrelated things.
nonisolated enum MemoryRanker {
    static let maximumEntries = 12

    /// Pinned facts and reply instructions always apply; the rest are the closest to the message.
    static func select(
        _ entries: [MemoryEntry],
        for message: String,
        maximumEntries: Int = maximumEntries,
        similarity: ((String, String) -> Double)? = nil
    ) -> [MemoryEntry] {
        guard entries.count > maximumEntries else {
            return entries.sorted { $0.pinned && !$1.pinned }
        }
        let messageWords = words(in: message)
        let closeness = similarity ?? semanticSimilarity(to: message)
        let scored = entries.enumerated().map { order, entry in
            let always = entry.pinned || entry.category == .instruction
            let shared = words(in: entry.text).intersection(messageWords).count
            let score = always ? 0 : Double(shared) + closeness(message, entry.text)
            return (entry: entry, order: order, always: always, score: score)
        }
        return scored
            .sorted { lhs, rhs in
                if lhs.always != rhs.always { return lhs.always }
                if lhs.entry.pinned != rhs.entry.pinned { return lhs.entry.pinned }
                return lhs.score != rhs.score ? lhs.score > rhs.score : lhs.order < rhs.order
            }
            .prefix(maximumEntries)
            .map(\.entry)
    }

    /// Distinct words without case or accents, ignoring very short ones.
    static func words(in text: String) -> Set<String> {
        Set(
            text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                .split { !$0.isLetter && !$0.isNumber }
                .map(String.init)
                .filter { $0.count > 2 || $0.allSatisfy(\.isNumber) }
        )
    }

    /// From 0 to 1, using Apple's on-device sentence embedding when the language has one.
    /// The message's language and embedding are looked up once for all the facts.
    private static func semanticSimilarity(to message: String) -> (String, String) -> Double {
        guard let language = NLLanguageRecognizer.dominantLanguage(for: message),
              let embedding = NLEmbedding.sentenceEmbedding(for: language)
        else { return { _, _ in 0 } }
        return { message, fact in
            let distance = embedding.distance(between: message, and: fact, distanceType: .cosine)
            return max(0, 1 - distance / 2)
        }
    }
}
