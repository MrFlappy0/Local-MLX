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
        MemoryScale.nominalBytes(bytes)
    }
}

extension MemoryScale {
    nonisolated init(_ reading: MemoryReading) {
        self.init(
            weightsBytes: reading.weightsBytes,
            workingBytes: reading.workingBytes,
            limitBytes: reading.limitBytes,
            physicalBytes: reading.physicalBytes,
            isOverLimit: reading.phase == .overLimit
        )
    }
}

extension LocalMLXWidgetMemory {
    /// Nil when there is nothing measured to show: no gauge is better than an invented one.
    nonisolated init?(_ reading: MemoryReading) {
        switch reading.phase {
        case .unavailable, .systemManaged, .loading: return nil
        case .noModel, .loaded, .overLimit: break
        }
        self.init(
            weightsBytes: reading.weightsBytes,
            workingBytes: reading.workingBytes,
            limitBytes: reading.limitBytes,
            isOverLimit: reading.phase == .overLimit
        )
    }
}
