import Foundation

/// The parts of a memory gauge as shares of its length, always between 0 and 1.
nonisolated struct MemoryScale: Equatable, Sendable {
    var weights = 0.0
    var working = 0.0
    var estimate = 0.0
    /// Where the limit is marked, when it falls on the scale.
    var limit: Double?
    var isOverLimit = false

    init(
        weightsBytes: Int64,
        workingBytes: Int64,
        limitBytes: Int64?,
        physicalBytes: Int64,
        isOverLimit: Bool
    ) {
        let total = Double(physicalBytes)
        guard total > 0 else { return }
        weights = Self.share(weightsBytes, of: total)
        working = min(Self.share(workingBytes, of: total), 1 - weights)
        limit = Self.limitShare(limitBytes, of: total)
        self.isOverLimit = isOverLimit
    }

    /// A model that has not run here yet: drawn as an outline, never as a measure.
    init(estimatedBytes: Int64, physicalBytes: Int64, limitBytes: Int64? = nil) {
        let total = Double(physicalBytes)
        guard total > 0 else { return }
        estimate = Self.share(estimatedBytes, of: total)
        limit = Self.limitShare(limitBytes, of: total)
        isOverLimit = estimatedBytes > min(limitBytes ?? physicalBytes, physicalBytes)
    }

    /// The size a device is sold with: an "8 GB" iPhone reports a little less.
    static func nominalBytes(_ bytes: Int64) -> Int64 {
        let gigabyte = 1_073_741_824.0
        return Int64((Double(bytes) / gigabyte).rounded() * gigabyte)
    }

    private static func share(_ bytes: Int64, of total: Double) -> Double {
        min(max(Double(bytes) / total, 0), 1)
    }

    private static func limitShare(_ bytes: Int64?, of total: Double) -> Double? {
        bytes.map { Double($0) / total }.flatMap { $0 > 0 && $0 < 1 ? $0 : nil }
    }
}
