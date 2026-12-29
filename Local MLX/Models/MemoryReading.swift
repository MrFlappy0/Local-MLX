import Foundation

/// What the model holds in memory, measured against the physical memory of this device.
nonisolated struct MemoryReading: Equatable, Sendable {
    enum Phase: Equatable, Sendable {
        /// Nothing measured yet, or no Metal device (iOS Simulator).
        case unavailable
        case noModel
        case loading
        case loaded
        /// More than the GPU's recommended working set.
        case overLimit
        /// Apple Intelligence runs outside the app: there is nothing to measure.
        case systemManaged
    }

    let physicalBytes: Int64
    let weightsBytes: Int64
    /// Conversation context and compute buffers: what MLX uses beyond the weights.
    let workingBytes: Int64
    /// Kept by MLX to answer faster, and given back on demand.
    let cacheBytes: Int64
    /// Metal's recommended working set on this device.
    let limitBytes: Int64?
    let phase: Phase

    init(
        snapshot: MLXMemorySnapshot?,
        physicalBytes: UInt64 = ProcessInfo.processInfo.physicalMemory,
        isModelLoaded: Bool,
        isLoading: Bool = false,
        isAppleModel: Bool = false
    ) {
        self.physicalBytes = Int64(clamping: physicalBytes)
        let active = Int64(max(snapshot?.activeBytes ?? 0, 0))
        // While loading, what arrives in memory is the weights: their final size is not known yet.
        let weights = isModelLoaded || isLoading
            ? min(Int64(max(snapshot?.modelBytes ?? (isLoading ? snapshot?.activeBytes ?? 0 : 0), 0)), active)
            : 0
        weightsBytes = weights
        workingBytes = active - weights
        cacheBytes = Int64(max(snapshot?.cacheBytes ?? 0, 0))
        let limit = snapshot?.recommendedMaxBytes.flatMap { $0 > 0 ? Int64($0) : nil }
        limitBytes = limit

        phase = if isLoading {
            .loading
        } else if isAppleModel {
            .systemManaged
        } else if snapshot == nil || (limit == nil && active == 0) {
            .unavailable
        } else if let limit, active > limit {
            .overLimit
        } else {
            isModelLoaded ? .loaded : .noModel
        }
    }

    var usedBytes: Int64 { weightsBytes + workingBytes }

    /// The size a device is sold with: an "8 GB" iPhone reports a little less.
    var nominalPhysicalBytes: Int64 { Self.nominal(physicalBytes) }

    static func nominal(_ bytes: Int64) -> Int64 {
        let gigabyte = 1_073_741_824.0
        return Int64((Double(bytes) / gigabyte).rounded() * gigabyte)
    }
}

/// The parts of a memory gauge as shares of its length, always between 0 and 1.
nonisolated struct MemoryScale: Equatable, Sendable {
    var weights = 0.0
    var working = 0.0
    var estimate = 0.0
    /// Where the limit is marked, when it falls on the scale.
    var limit: Double?
    var isOverLimit = false

    init(_ reading: MemoryReading) {
        let total = Double(reading.physicalBytes)
        guard total > 0 else { return }
        weights = Self.share(reading.weightsBytes, of: total)
        working = min(Self.share(reading.workingBytes, of: total), 1 - weights)
        limit = Self.limitShare(reading.limitBytes, of: total)
        isOverLimit = reading.phase == .overLimit
    }

    /// A model that has not run here yet: drawn as an outline, never as a measure.
    init(estimatedBytes: Int64, physicalBytes: Int64, limitBytes: Int64? = nil) {
        let total = Double(physicalBytes)
        guard total > 0 else { return }
        estimate = Self.share(estimatedBytes, of: total)
        limit = Self.limitShare(limitBytes, of: total)
        isOverLimit = estimatedBytes > min(limitBytes ?? physicalBytes, physicalBytes)
    }

    private static func share(_ bytes: Int64, of total: Double) -> Double {
        min(max(Double(bytes) / total, 0), 1)
    }

    private static func limitShare(_ bytes: Int64?, of total: Double) -> Double? {
        bytes.map { Double($0) / total }.flatMap { $0 > 0 && $0 < 1 ? $0 : nil }
    }
}
