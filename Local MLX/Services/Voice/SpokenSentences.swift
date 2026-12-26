import Foundation

/// Cuts a reply into sentences as it is written, so reading can start before it ends.
nonisolated struct SpokenSentences {
    private var count = 0

    /// The sentences completed since the last call. Unless the reply is final, the last one may
    /// still be growing and is kept back. Code blocks are never read.
    mutating func new(in markdown: String, isFinal: Bool) -> [String] {
        var text = markdown
        let fences = text.ranges(of: "```")
        if !fences.count.isMultiple(of: 2), let open = fences.last {
            text = String(text[..<open.lowerBound])
        }
        let all = NeuralSpeechPlayer.sentences(in: ResponseSpeechCoordinator.plainSpeechText(from: text))
        let end = isFinal ? all.count : max(all.count - 1, 0)
        guard end > count else { return [] }
        defer { count = end }
        return Array(all[count..<end])
    }
}
