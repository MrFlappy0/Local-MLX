import Foundation
import MLX
import Metal

/// Gate for everything that starts MLX: model loading and the `Memory` and `GPU` calls. The iOS
/// Simulator has no Metal compute device, and touching one there crashes in
/// `mlx::core::metal::Device`, so nothing reaches MLX without this check.
nonisolated enum MLXDeviceGate {
    static let hasMetalDevice: Bool = {
        #if targetEnvironment(simulator)
        false
        #else
        MTLCreateSystemDefaultDevice() != nil
        #endif
    }()

    /// What iOS still grants this app before stopping it. Nil where there is no such limit.
    static var availableProcessMemoryBytes: Int64? {
        #if os(iOS) && !targetEnvironment(simulator)
        let bytes = os_proc_available_memory()
        return bytes > 0 ? Int64(bytes) : nil
        #else
        nil
        #endif
    }

    static var activeMemory: Int { hasMetalDevice ? Memory.activeMemory : 0 }
    static var cacheMemory: Int { hasMetalDevice ? Memory.cacheMemory : 0 }
    static var peakMemory: Int { hasMetalDevice ? Memory.peakMemory : 0 }

    static func maxRecommendedWorkingSetBytes() -> Int? {
        hasMetalDevice ? GPU.maxRecommendedWorkingSetBytes() : nil
    }

    static func clearCache() {
        guard hasMetalDevice else { return }
        Memory.clearCache()
    }

    static func resetPeakMemory() {
        guard hasMetalDevice else { return }
        Memory.peakMemory = 0
    }

    static func setCacheLimit(_ bytes: Int) {
        guard hasMetalDevice else { return }
        Memory.cacheLimit = bytes
    }
}

nonisolated struct MLXMemorySnapshot: Equatable, Sendable {
    let activeBytes: Int
    let cacheBytes: Int
    let peakBytes: Int
    let recommendedMaxBytes: Int?
    let modelBytes: Int?

    var totalResidentBytes: Int {
        activeBytes + cacheBytes
    }

    var utilizationRatio: Double? {
        guard let recommendedMaxBytes, recommendedMaxBytes > 0 else { return nil }
        return min(max(Double(activeBytes) / Double(recommendedMaxBytes), 0), 1)
    }
}
