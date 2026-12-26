import Foundation

/// Decides from the microphone level when someone has finished speaking.
nonisolated struct EndOfSpeechDetector: Sendable {
    enum Verdict: Equatable, Sendable {
        case finished
        case nothingHeard
    }

    /// Silence that ends a turn.
    var pause = 1.4
    /// How long to wait for a first word.
    var patience = 9.0
    var longestTurn = 60.0

    private var noiseFloor: Float?
    private var speech = 0.0
    private var quiet = 0.0
    private var elapsed = 0.0
    private var isDecided = false

    /// Takes one buffer and answers once, when the turn is over.
    mutating func process(level: Float, duration: Double) -> Verdict? {
        guard !isDecided else { return nil }
        elapsed += duration
        // Follows a quieter room at once and a louder one slowly, so speech isn't taken for noise.
        let floor = min(noiseFloor.map { min($0 * 1.002, level) } ?? level, 0.01)
        noiseFloor = floor

        if level > max(0.008, floor * 3) {
            speech += duration
            quiet = 0
        } else {
            quiet += duration
        }

        let hasSpoken = speech >= 0.25
        let verdict: Verdict? = if hasSpoken, quiet >= pause {
            .finished
        } else if !hasSpoken, elapsed >= patience {
            .nothingHeard
        } else if elapsed >= longestTurn {
            hasSpoken ? .finished : .nothingHeard
        } else {
            nil
        }
        isDecided = verdict != nil
        return verdict
    }
}
