import Foundation
#if canImport(Metal)
import Metal
#endif

nonisolated enum AppleDeviceFormFactor: String, Codable, Equatable, Sendable {
    case mac
    case iPad
    case iPhone
    case other
}

nonisolated struct AppleSiliconHardwareProfile: Equatable, Sendable {
    let chipName: String
    let memoryBandwidthGBPerSecond: Double
    let physicalMemoryBytes: UInt64
    let isMobileDevice: Bool
    let chipFamily: String
    let deviceFormFactor: AppleDeviceFormFactor
    let recommendedMaxWorkingSetBytes: UInt64?
    let metalDeviceName: String?
    let performanceCoreCount: Int?
    let supportsAppleGPUFamily9: Bool
    let isFallbackUnknownChip: Bool

    init(
        chipName: String,
        memoryBandwidthGBPerSecond: Double,
        physicalMemoryBytes: UInt64 = ProcessInfo.processInfo.physicalMemory,
        isMobileDevice: Bool = Self.defaultIsMobileDevice,
        chipFamily: String? = nil,
        deviceFormFactor: AppleDeviceFormFactor? = nil,
        recommendedMaxWorkingSetBytes: UInt64? = nil,
        metalDeviceName: String? = nil,
        performanceCoreCount: Int? = nil,
        supportsAppleGPUFamily9: Bool = false,
        isFallbackUnknownChip: Bool = false
    ) {
        self.chipName = chipName
        self.memoryBandwidthGBPerSecond = memoryBandwidthGBPerSecond
        self.physicalMemoryBytes = physicalMemoryBytes
        self.isMobileDevice = isMobileDevice
        self.chipFamily = chipFamily ?? Self.inferredChipFamily(from: chipName)
        self.deviceFormFactor = deviceFormFactor ?? (isMobileDevice ? .iPhone : .mac)
        self.recommendedMaxWorkingSetBytes = recommendedMaxWorkingSetBytes
        self.metalDeviceName = metalDeviceName
        self.performanceCoreCount = performanceCoreCount
        self.supportsAppleGPUFamily9 = supportsAppleGPUFamily9
        self.isFallbackUnknownChip = isFallbackUnknownChip
    }

    static var defaultIsMobileDevice: Bool {
        #if os(iOS)
        true
        #else
        false
        #endif
    }

    static let current: AppleSiliconHardwareProfile = {
        let physicalMemory = ProcessInfo.processInfo.physicalMemory
        let perfCores = readSysctlInt("hw.perflevel0.physicalcpu")

        var workingSetBytes: UInt64?
        var gpuName: String?
        var supportsFamily9 = false
        #if canImport(Metal)
        if let device = MTLCreateSystemDefaultDevice() {
            let maxWorkingSet = device.recommendedMaxWorkingSetSize
            if maxWorkingSet > 0 {
                workingSetBytes = maxWorkingSet
            }
            gpuName = device.name
            supportsFamily9 = device.supportsFamily(.apple9)
        }
        #endif

        #if os(macOS)
        let brand = readSysctlString("machdep.cpu.brand_string") ?? gpuName ?? "Apple Silicon"
        let bandwidth = estimatedBandwidthGBPerSecond(forChipName: brand)
        return AppleSiliconHardwareProfile(
            chipName: brand,
            memoryBandwidthGBPerSecond: bandwidth,
            physicalMemoryBytes: physicalMemory,
            isMobileDevice: false,
            deviceFormFactor: .mac,
            recommendedMaxWorkingSetBytes: workingSetBytes,
            metalDeviceName: gpuName,
            performanceCoreCount: perfCores,
            supportsAppleGPUFamily9: supportsFamily9,
            isFallbackUnknownChip: !isKnownChipName(brand)
        )
        #else
        if let machine = readSysctlString("hw.machine") {
            let profile = estimatedProfile(forMachineIdentifier: machine)
            let lower = machine.lowercased()
            let formFactor: AppleDeviceFormFactor = lower.hasPrefix("ipad") ? .iPad : (lower.hasPrefix("iphone") ? .iPhone : .other)
            return AppleSiliconHardwareProfile(
                chipName: profile.chipName,
                memoryBandwidthGBPerSecond: profile.bandwidthGBPerSecond,
                physicalMemoryBytes: physicalMemory,
                isMobileDevice: true,
                deviceFormFactor: formFactor,
                recommendedMaxWorkingSetBytes: workingSetBytes,
                metalDeviceName: gpuName,
                performanceCoreCount: perfCores,
                supportsAppleGPUFamily9: supportsFamily9,
                isFallbackUnknownChip: profile.isFallback
            )
        }
        return AppleSiliconHardwareProfile(
            chipName: gpuName ?? "Apple Silicon",
            memoryBandwidthGBPerSecond: 60,
            physicalMemoryBytes: physicalMemory,
            isMobileDevice: true,
            deviceFormFactor: .iPhone,
            recommendedMaxWorkingSetBytes: workingSetBytes,
            metalDeviceName: gpuName,
            performanceCoreCount: perfCores,
            supportsAppleGPUFamily9: supportsFamily9,
            isFallbackUnknownChip: true
        )
        #endif
    }()

    static func estimatedProfile(forMachineIdentifier machine: String) -> (chipName: String, bandwidthGBPerSecond: Double, isFallback: Bool) {
        let trimmed = machine.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        // iPhone 17 / A19 & A19 Pro family (iPhone18,x)
        if lower.hasPrefix("iphone18,") {
            if lower == "iphone18,3" || lower == "iphone18,4" || lower == "iphone18,5" || lower == "iphone18,6" {
                return ("Apple A19 Pro", 75, false)
            }
            return ("Apple A19", 68, false)
        }
        // iPhone 16 / A18 & A18 Pro family (iPhone17,x)
        if lower.hasPrefix("iphone17,") {
            if lower == "iphone17,1" || lower == "iphone17,2" {
                return ("Apple A18 Pro", 60, false)
            }
            return ("Apple A18", 60, false)
        }
        // iPhone 15 Pro / A17 Pro family (iPhone16,x)
        if lower.hasPrefix("iphone16,") {
            return ("Apple A17 Pro", 51.2, false)
        }
        // iPhone 14 Pro & 15 / A16 Bionic family (iPhone15,x)
        if lower.hasPrefix("iphone15,") {
            return ("Apple A16 Bionic", 51.2, false)
        }
        // Future unknown iPhone generations (safe conservative baseline)
        if lower.hasPrefix("iphone") {
            return ("Apple A-Series", 68, true)
        }
        // iPad M-series families
        if lower.hasPrefix("ipad17,") {
            return ("Apple M5", 153, false)
        }
        if lower.hasPrefix("ipad16,") {
            return ("Apple M4", 120, false)
        }
        if lower.hasPrefix("ipad15,") {
            return ("Apple M2", 100, false)
        }
        if lower.hasPrefix("ipad14,") {
            return ("Apple M2", 100, false)
        }
        if lower.hasPrefix("ipad13,") {
            return ("Apple M1", 68, false)
        }
        if lower.hasPrefix("ipad") {
            return ("Apple Silicon iPad", 100, true)
        }
        if lower.hasPrefix("arm64") || lower.hasPrefix("x86_64") {
            return ("Apple Silicon Simulator", 100, true)
        }
        return ("Apple Silicon", 60, true)
    }

    static func estimatedBandwidthGBPerSecond(forChipName rawName: String) -> Double {
        let lower = rawName.lowercased()
        if lower.contains("m5") {
            if lower.contains("ultra") { return 1_228 }
            if lower.contains("max") { return 614 }
            if lower.contains("pro") { return 307 }
            return 153
        }
        if lower.contains("m4") {
            if lower.contains("ultra") { return 819 }
            if lower.contains("max") { return 546 }
            if lower.contains("pro") { return 273 }
            return 120
        }
        if lower.contains("m3") {
            if lower.contains("ultra") { return 800 }
            if lower.contains("max") { return 400 }
            if lower.contains("pro") { return 150 }
            return 100
        }
        if lower.contains("m2") {
            if lower.contains("ultra") { return 800 }
            if lower.contains("max") { return 400 }
            if lower.contains("pro") { return 200 }
            return 100
        }
        if lower.contains("m1") {
            if lower.contains("ultra") { return 800 }
            if lower.contains("max") { return 400 }
            if lower.contains("pro") { return 200 }
            return 68
        }
        if lower.contains("a19") {
            return lower.contains("pro") ? 75 : 68
        }
        if lower.contains("a18") {
            return 60
        }
        if lower.contains("a17") || lower.contains("a16") {
            return 51.2
        }
        // Safe tier-based fallback for future unknown Apple Silicon generations (e.g. M6+)
        if lower.contains("ultra") { return 1_200 }
        if lower.contains("max") { return 600 }
        if lower.contains("pro") { return 300 }
        return 120
    }

    static func isKnownChipName(_ rawName: String) -> Bool {
        let lower = rawName.lowercased()
        return ["m5", "m4", "m3", "m2", "m1", "a19", "a18", "a17", "a16"].contains { lower.contains($0) }
    }

    static func recommendedWiredFraction(
        for profile: MLXPerformanceProfile,
        isMobile: Bool = current.isMobileDevice,
        physicalMemoryBytes: UInt64 = current.physicalMemoryBytes
    ) -> Double {
        let effective = resolveProfile(profile, isMobile: isMobile, physicalMemoryBytes: physicalMemoryBytes)
        let eightGiB: UInt64 = 7_500_000_000
        if isMobile {
            if physicalMemoryBytes >= eightGiB {
                switch effective {
                case .maxPerformance: return 0.62
                case .balanced: return 0.55
                case .energyEfficient: return 0.42
                case .lowMemory, .automatic: return 0.35
                }
            }
            switch effective {
            case .maxPerformance: return 0.50
            case .balanced: return 0.45
            case .energyEfficient: return 0.38
            case .lowMemory, .automatic: return 0.32
            }
        }
        switch effective {
        case .maxPerformance: return 0.85
        case .balanced: return 0.75
        case .energyEfficient: return 0.52
        case .lowMemory, .automatic: return 0.45
        }
    }

    static func recommendedCacheLimitFraction(
        for profile: MLXPerformanceProfile,
        isMobile: Bool = current.isMobileDevice,
        physicalMemoryBytes: UInt64 = current.physicalMemoryBytes
    ) -> Double {
        let effective = resolveProfile(profile, isMobile: isMobile, physicalMemoryBytes: physicalMemoryBytes)
        let eightGiB: UInt64 = 7_500_000_000
        if isMobile {
            if physicalMemoryBytes >= eightGiB {
                switch effective {
                case .maxPerformance: return 0.45
                case .balanced: return 0.35
                case .energyEfficient: return 0.25
                case .lowMemory, .automatic: return 0.20
                }
            }
            return 0.20
        }
        switch effective {
        case .maxPerformance: return 0.85
        case .balanced: return 0.70
        case .energyEfficient: return 0.40
        case .lowMemory, .automatic: return 0.35
        }
    }

    static func recommendedPrefillStepSize(
        for profile: MLXPerformanceProfile,
        isMobile: Bool = current.isMobileDevice,
        physicalMemoryBytes: UInt64 = current.physicalMemoryBytes
    ) -> Int {
        let effective = resolveProfile(profile, isMobile: isMobile, physicalMemoryBytes: physicalMemoryBytes)
        let eightGiB: UInt64 = 7_500_000_000
        let twentyFourGiB: UInt64 = 22_000_000_000
        if isMobile {
            if physicalMemoryBytes >= eightGiB {
                switch effective {
                case .maxPerformance: return 512
                case .balanced: return 512
                case .energyEfficient, .lowMemory, .automatic: return 256
                }
            }
            return 256
        }
        switch effective {
        case .maxPerformance:
            return physicalMemoryBytes >= twentyFourGiB ? 2_048 : 1_024
        case .balanced:
            return 1_024
        case .energyEfficient:
            return 512
        case .lowMemory, .automatic:
            return 256
        }
    }

    static func recommendedMaxKVSize(
        for profile: MLXPerformanceProfile,
        isMobile: Bool = current.isMobileDevice,
        physicalMemoryBytes: UInt64 = current.physicalMemoryBytes
    ) -> Int? {
        // Heat and Low Power Mode come and go during a chat. A KV limit that follows them makes
        // the session drop its cache and read the whole conversation again.
        let effective = resolveProfile(
            profile,
            isMobile: isMobile,
            physicalMemoryBytes: physicalMemoryBytes,
            ignoringPowerState: true
        )
        let eightGiB: UInt64 = 7_500_000_000
        if isMobile {
            switch effective {
            case .maxPerformance:
                return physicalMemoryBytes >= eightGiB ? nil : 6_144
            case .balanced:
                return physicalMemoryBytes >= eightGiB ? 6_144 : 4_096
            case .energyEfficient, .lowMemory, .automatic:
                return 4_096
            }
        }
        switch effective {
        case .maxPerformance: return nil
        case .balanced: return nil
        case .energyEfficient: return 8_192
        case .lowMemory, .automatic: return 4_096
        }
    }

    private static func resolveProfile(
        _ profile: MLXPerformanceProfile,
        isMobile: Bool,
        physicalMemoryBytes: UInt64,
        ignoringPowerState: Bool = false
    ) -> MLXPerformanceProfile {
        guard profile == .automatic else { return profile }
        let syntheticHardware = AppleSiliconHardwareProfile(
            chipName: current.chipName,
            memoryBandwidthGBPerSecond: current.memoryBandwidthGBPerSecond,
            physicalMemoryBytes: physicalMemoryBytes,
            isMobileDevice: isMobile
        )
        guard ignoringPowerState else { return profile.resolved(hardware: syntheticHardware) }
        return profile.resolved(thermalState: .nominal, lowPowerMode: false, hardware: syntheticHardware)
    }

    /// Rough theoretical decode ceiling from unified memory bandwidth and active model weight bytes.
    static func estimatedDecodeTokensPerSecond(
        weightBytes: Int64?,
        bandwidthGBPerSecond: Double = current.memoryBandwidthGBPerSecond
    ) -> Double? {
        guard let weightBytes, weightBytes > 0, bandwidthGBPerSecond > 0 else { return nil }
        let weightGigabytes = Double(weightBytes) / 1_000_000_000.0
        guard weightGigabytes > 0 else { return nil }
        let raw = (bandwidthGBPerSecond * 0.72) / weightGigabytes
        guard raw.isFinite, raw >= 0.5 else { return nil }
        return min(raw, 400)
    }

    private static func inferredChipFamily(from chipName: String) -> String {
        let lower = chipName.lowercased()
        for family in ["m5", "m4", "m3", "m2", "m1", "a19", "a18", "a17", "a16"] where lower.contains(family) {
            return family.uppercased()
        }
        return "Apple Silicon"
    }

    private static func readSysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 1 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }

    private static func readSysctlInt(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0, value > 0 else { return nil }
        return Int(value)
    }
}
