import Foundation

/// How much of the model's context window the open chat takes.
nonisolated struct ContextUsage: Equatable, Sendable {
    let tokens: Int
    let window: Int
    /// What the prompt may take before older messages are summarized.
    let budget: Int

    init?(tokens: Int?, window: Int, maxOutputTokens: Int) {
        guard let tokens, tokens > 0, window > 0 else { return nil }
        self.tokens = tokens
        self.window = window
        budget = ContextCompaction.budget(window: window, maxOutputTokens: maxOutputTokens)
    }

    var fraction: Double { min(Double(tokens) / Double(window), 1) }

    /// Close to the point where `ContextCompaction` steps in.
    var isNearlyFull: Bool { Double(tokens) >= Double(budget) * 0.9 }
}
