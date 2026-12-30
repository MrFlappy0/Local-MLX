import Foundation

/// Picks, in a page too long for the prompt, the blocks that speak about the question.
nonisolated enum WebPassages {
    /// `text` holds one block per line. The first block, which usually says what the page is
    /// about, is always kept; then come the blocks naming the most words of the query, each with
    /// the block after it, where the value under a heading stands. Room left over goes to the
    /// beginning of the page. Blocks stay in page order.
    static func select(from text: String, for query: String, maximumCharacters: Int) -> (text: String, isCut: Bool) {
        guard text.count > maximumCharacters else { return (text, false) }
        let beginning = (String(text.prefix(maximumCharacters)), true)
        let words = words(in: query).subtracting(self.words(in: WebSearchPrompt.fillerWords.joined(separator: " ")))
        let blocks = text.split(separator: "\n").map(String.init)
        guard !words.isEmpty, blocks.count > 1 else { return beginning }

        let matches = blocks.enumerated().compactMap { index, block -> (index: Int, score: Int)? in
            let found = words.intersection(self.words(in: block)).count
            guard index > 0, found > 0 else { return nil }
            // Facts asked for on the web are often figures and dates.
            return (index, found * 2 + (block.contains(where: \.isNumber) ? 1 : 0))
        }
        guard !matches.isEmpty else { return beginning }

        let lead = String(blocks[0].prefix(maximumCharacters / 4))
        var kept = [0: lead]
        var room = maximumCharacters - lead.count
        let ranked = matches.sorted { ($0.score, $1.index) > ($1.score, $0.index) }
        let wanted = ranked.flatMap { [$0.index, $0.index + 1] } + Array(blocks.indices)
        for index in wanted where index < blocks.count && kept[index] == nil {
            guard room > 80 else { break }
            let block = String(blocks[index].prefix(room - 1))
            kept[index] = block
            room -= block.count + 1
        }
        return (kept.sorted { $0.key < $1.key }.map(\.value).joined(separator: "\n"), true)
    }

    private static func words(in text: String) -> Set<String> {
        Set(text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber }
            .filter { $0.count > 2 || $0.allSatisfy(\.isNumber) }
            .map(String.init))
    }
}
