import Foundation

/// The earlier part of a chat, condensed once it no longer fits in the model.
nonisolated struct ContextSummary: Equatable, Sendable {
    let text: String
    /// The messages the summary stands for, so an edited chat is not given an outdated one.
    let covered: [String]

    func applies(to messages: [ChatMessage]) -> Bool {
        messages.count >= covered.count && zip(covered, messages).allSatisfy { $0 == $1.content }
    }
}

/// Decides what the model is given when a chat no longer fits. The transcript itself never changes.
nonisolated enum ContextCompaction {
    static let appleModelWindow = 4_096
    static let fallbackWindow = 32_768
    /// Counted in bytes, so scripts written with several bytes per character are not underestimated.
    private static let bytesPerToken = 3
    private static let tokensPerImage = 600

    /// The smaller of the cache limit and what the model was trained for.
    static func window(maxKVSize: Int?, modelLimit: Int?) -> Int {
        [maxKVSize, modelLimit].compactMap { $0 }.min() ?? fallbackWindow
    }

    /// What the prompt may take, leaving room for the reply.
    static func budget(window: Int, maxOutputTokens: Int) -> Int {
        window - min(maxOutputTokens, window / 4)
    }

    static func tokens(_ text: String) -> Int {
        text.utf8.count / bytesPerToken + 1
    }

    static func tokens(_ message: ChatMessage) -> Int {
        let images = message.attachments?.filter { $0.imageData != nil }.count ?? 0
        return tokens(message.modelPrompt ?? message.content) + 4 + images * tokensPerImage
    }

    /// How many leading messages to summarize, or nil when everything fits. What is kept starts with
    /// a question, holds at least the last exchange and fills at most half of the budget.
    static func cut(_ history: [ChatMessage], fixedTokens: Int, budget: Int) -> Int? {
        let costs = history.map { tokens($0) }
        guard fixedTokens + costs.reduce(0, +) > budget else { return nil }

        var kept = 0
        var cut: Int?
        for index in history.indices.reversed() {
            kept += costs[index]
            guard history[index].role == .user else { continue }
            if cut == nil || kept <= budget / 2 { cut = index }
            if kept > budget / 2 { break }
        }
        return cut.flatMap { $0 > 0 ? $0 : nil }
    }

    /// The history handed to the model: the summary as a first exchange, then what it does not cover.
    static func history(_ messages: [ChatMessage], summary: ContextSummary?) -> [ChatMessage] {
        guard let summary, summary.applies(to: messages) else { return messages }
        return [
            ChatMessage(id: UUID(), role: .user, content: "Summary of our conversation so far:\n\n" + summary.text),
            ChatMessage(id: UUID(), role: .assistant, content: "Understood."),
        ] + messages.dropFirst(summary.covered.count)
    }

    /// What is summarized, with the documents and pages that came with each question.
    static func transcript(_ history: [ChatMessage]) -> String {
        history
            .map { "\($0.role == .user ? "User" : "Assistant"): \($0.modelPrompt ?? $0.content)" }
            .joined(separator: "\n\n")
    }
}
