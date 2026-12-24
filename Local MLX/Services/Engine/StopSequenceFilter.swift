import Foundation

/// Stateful cross-chunk stop sequence filter that holds back potential partial stop-sequence
/// suffixes until either a full match is confirmed (suppressing it) or a mismatch proves safety.
nonisolated struct StopSequenceFilter: Sendable {
    private let stopSequences: [String]
    private let maxStopLength: Int
    private var pendingBuffer = ""
    private(set) var didHitStop = false

    init(stopSequences: [String]) {
        var unique: [String] = []
        var seen: Set<String> = []
        for seq in stopSequences where !seq.isEmpty {
            if seen.insert(seq).inserted {
                unique.append(seq)
            }
        }
        self.stopSequences = unique
        self.maxStopLength = unique.map(\.count).max() ?? 0
    }

    mutating func push(_ chunk: String) -> (emitted: String, didHitStop: Bool) {
        if didHitStop { return ("", true) }
        guard !stopSequences.isEmpty else { return (chunk, false) }
        guard !chunk.isEmpty else { return ("", false) }

        pendingBuffer.append(contentsOf: chunk)

        var earliestRange: Range<String.Index>?
        for stop in stopSequences {
            if let range = pendingBuffer.range(of: stop) {
                if let current = earliestRange {
                    if range.lowerBound < current.lowerBound {
                        earliestRange = range
                    }
                } else {
                    earliestRange = range
                }
            }
        }

        if let earliestRange {
            let emitted = String(pendingBuffer[..<earliestRange.lowerBound])
            pendingBuffer.removeAll(keepingCapacity: false)
            didHitStop = true
            return (emitted, true)
        }

        let maxHoldback = min(pendingBuffer.count, max(maxStopLength - 1, 0))
        var holdback = 0
        if maxHoldback > 0 {
            for length in stride(from: maxHoldback, through: 1, by: -1) {
                let suffixStart = pendingBuffer.index(pendingBuffer.endIndex, offsetBy: -length)
                let suffix = pendingBuffer[suffixStart...]
                if stopSequences.contains(where: { $0.hasPrefix(suffix) }) {
                    holdback = length
                    break
                }
            }
        }

        if holdback == 0 {
            let emitted = pendingBuffer
            pendingBuffer.removeAll(keepingCapacity: true)
            return (emitted, false)
        }

        let splitIndex = pendingBuffer.index(pendingBuffer.endIndex, offsetBy: -holdback)
        let emitted = String(pendingBuffer[..<splitIndex])
        pendingBuffer = String(pendingBuffer[splitIndex...])
        return (emitted, false)
    }

    mutating func flush() -> String {
        guard !didHitStop else {
            pendingBuffer.removeAll(keepingCapacity: false)
            return ""
        }
        let tail = pendingBuffer
        pendingBuffer.removeAll(keepingCapacity: false)
        return tail
    }
}
