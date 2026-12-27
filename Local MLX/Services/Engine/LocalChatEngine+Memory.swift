import Foundation
import MLX
import MLXLMCommon

/// Memory the engine holds: budgets, cache trimming and pressure responses.
extension LocalChatEngine {
    /// Returns a current snapshot of MLX GPU active, cache, peak, and model tensor memory.
    func memorySnapshot() -> MLXMemorySnapshot {
        // MLXDeviceGate returns neutral values on the Simulator, which has no
        // Metal compute device for MLX.
        MLXMemorySnapshot(
            activeBytes: MLXDeviceGate.activeMemory,
            cacheBytes: MLXDeviceGate.cacheMemory,
            peakBytes: MLXDeviceGate.peakMemory,
            recommendedMaxBytes: MLXDeviceGate.maxRecommendedWorkingSetBytes(),
            modelBytes: loadedModelBytes
        )
    }

    /// Restarts the countdown that releases MLX's buffer cache. The model and its KV cache stay.
    func scheduleIdleCacheTrim() {
        idleTrimTask?.cancel()
        let delay = Self.idleCacheTrimDelay(isMobile: AppleSiliconHardwareProfile.current.isMobileDevice)
        idleTrimTask = Task { [weak self] in
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            await self?.trimIdleCache()
        }
    }

    private func trimIdleCache() {
        guard case .idle = operation else { return }
        // An idle API client pays for its history again rather than hold memory for it.
        externalSessions.removeAll()
        MLXDeviceGate.clearCache()
    }

    /// Computes a safe, model-aware Metal wired-memory budget for the active Apple Silicon / iPhone hardware and profile.
    nonisolated static func wiredLimitBytes(
        for profile: MLXPerformanceProfile,
        recommendedMaxBytes: Int? = MLXDeviceGate.maxRecommendedWorkingSetBytes(),
        hardwareProfile: AppleSiliconHardwareProfile = .current,
        loadedModelBytes: Int? = nil
    ) -> Int {
        let resolvedProfile = profile.resolved(hardware: hardwareProfile)
        let rawMax = recommendedMaxBytes.flatMap { $0 > 0 ? $0 : nil }
            ?? Int(min(hardwareProfile.physicalMemoryBytes, UInt64(Int.max)))
        let fraction = AppleSiliconHardwareProfile.recommendedWiredFraction(
            for: resolvedProfile,
            isMobile: hardwareProfile.isMobileDevice,
            physicalMemoryBytes: hardwareProfile.physicalMemoryBytes
        )
        let profileCap = Int(Double(rawMax) * fraction)
        let minimumFloor = hardwareProfile.isMobileDevice ? 256 * 1_024 * 1_024 : 512 * 1_024 * 1_024

        let target: Int
        if let loadedModelBytes, loadedModelBytes > 0 {
            let kvHeadroomBytes: Int
            if hardwareProfile.isMobileDevice {
                kvHeadroomBytes = (resolvedProfile == .maxPerformance || resolvedProfile == .balanced)
                    ? 256 * 1_024 * 1_024
                    : 128 * 1_024 * 1_024
            } else {
                switch resolvedProfile {
                case .maxPerformance:
                    kvHeadroomBytes = 1_536 * 1_024 * 1_024
                case .balanced:
                    kvHeadroomBytes = 1_024 * 1_024 * 1_024
                case .energyEfficient, .lowMemory, .automatic:
                    kvHeadroomBytes = 512 * 1_024 * 1_024
                }
            }
            let modelBudget = Int(Double(loadedModelBytes) * 1.45) + kvHeadroomBytes
            target = min(profileCap, max(modelBudget, min(minimumFloor, rawMax)))
        } else {
            target = profileCap
        }

        return min(max(target, min(minimumFloor, rawMax)), rawMax)
    }

    func withWiredBudget<R>(
        for profile: MLXPerformanceProfile,
        _ body: () async throws -> R
    ) async rethrows -> R {
        let resolvedProfile = profile.resolved()
        var wiredBytes = Self.wiredLimitBytes(
            for: resolvedProfile,
            loadedModelBytes: loadedModelBytes
        )
        if PlatformRuntimeMonitor.isConstrainedThermalState(ProcessInfo.processInfo.thermalState) {
            wiredBytes = max(wiredBytes / 2, 128 * 1_024 * 1_024)
        }
        let ticket = WiredMemoryTicket(
            size: wiredBytes,
            policy: WiredFixedPolicy(limit: wiredBytes),
            kind: .active
        )
        _ = await ticket.start()
        do {
            let result = try await body()
            _ = await ticket.end()
            return result
        } catch {
            _ = await ticket.end()
            throw error
        }
    }

    /// Applies an MLX GPU cache limit aligned with the selected performance profile and device RAM.
    func applyMemoryPolicy(for profile: MLXPerformanceProfile) {
        let resolvedProfile = profile.resolved()
        if let maxRecommended = MLXDeviceGate.maxRecommendedWorkingSetBytes(), maxRecommended > 0 {
            let target = Int(Double(maxRecommended) * resolvedProfile.cacheLimitFraction)
            let floor = AppleSiliconHardwareProfile.current.isMobileDevice ? 128 * 1_024 * 1_024 : 256 * 1_024 * 1_024
            let bounded = min(max(target, min(floor, maxRecommended)), maxRecommended)
            MLXDeviceGate.setCacheLimit(bounded)
        }
    }

    /// Trims cached Metal buffers and disposable external API sessions when entering background on iOS.
    func trimCacheForBackground() {
        externalSessions.removeAll()
        if case .idle = operation {
            MLXDeviceGate.clearCache()
        }
    }

    /// Responds to OS memory warnings by clearing Metal buffer caches and optionally unloading an idle model.
    func handleMemoryPressure(unloadIfIdle: Bool) -> Bool {
        externalSessions.removeAll()
        MLXDeviceGate.clearCache()
        // The Apple model holds no app memory, so there is nothing to release.
        if unloadIfIdle, appleConversation == nil, case .idle = operation {
            return unload()
        }
        return false
    }
}
