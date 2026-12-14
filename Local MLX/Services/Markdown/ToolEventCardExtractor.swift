import Foundation

nonisolated struct ToolEventCardItem: Identifiable, Equatable, Sendable {
    let id: Int
    let kindTitle: String
    let iconName: String
    let payload: String
}

nonisolated enum ToolEventCardExtractor {
    private static let toolCallRegex = try? NSRegularExpression(
        pattern: #"<tool_call>\s*([\s\S]*?)\s*</tool_call>"#,
        options: [.caseInsensitive]
    )
    private static let toolResultRegex = try? NSRegularExpression(
        pattern: #"<tool_result>\s*([\s\S]*?)\s*</tool_result>"#,
        options: [.caseInsensitive]
    )

    static func extract(from text: String) -> (cleanedText: String, cards: [ToolEventCardItem]) {
        guard text.contains("<tool_call>") || text.contains("<tool_result>") else {
            return (text, [])
        }
        var cards: [ToolEventCardItem] = []
        var working = text
        var idx = 0

        let patterns: [(regex: NSRegularExpression?, title: String, icon: String)] = [
            (toolCallRegex, String(localized: "Tool Call"), "wrench.and.screwdriver"),
            (toolResultRegex, String(localized: "Tool Result"), "tray.full"),
        ]
        for entry in patterns {
            guard let regex = entry.regex else { continue }
            let nsRange = NSRange(working.startIndex..., in: working)
            for match in regex.matches(in: working, range: nsRange) {
                if match.numberOfRanges > 1, let range = Range(match.range(at: 1), in: working) {
                    let body = String(working[range]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !body.isEmpty {
                        cards.append(ToolEventCardItem(id: idx, kindTitle: entry.title, iconName: entry.icon, payload: body))
                        idx += 1
                    }
                }
            }
            working = regex.stringByReplacingMatches(in: working, range: nsRange, withTemplate: "")
        }
        return (working.trimmingCharacters(in: .whitespacesAndNewlines), cards)
    }
}
