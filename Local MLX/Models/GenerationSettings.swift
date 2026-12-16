import Foundation

nonisolated enum MLXPerformanceProfile: String, Codable, CaseIterable, Identifiable, Sendable {
    case automatic
    case energyEfficient
    case balanced
    case maxPerformance
    case lowMemory

    var id: String { rawValue }

    static var platformDefault: MLXPerformanceProfile {
        #if os(iOS)
        return ProcessInfo.processInfo.physicalMemory >= 7_500_000_000 ? .balanced : .lowMemory
        #else
        return .balanced
        #endif
    }

    func resolved(
        thermalState: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState,
        lowPowerMode: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled,
        hardware: AppleSiliconHardwareProfile = .current
    ) -> MLXPerformanceProfile {
        guard self == .automatic else { return self }
        if thermalState == .serious || thermalState == .critical {
            return hardware.isMobileDevice ? .lowMemory : .energyEfficient
        }
        if lowPowerMode {
            return .energyEfficient
        }
        if hardware.isMobileDevice {
            return hardware.physicalMemoryBytes >= 7_500_000_000 ? .balanced : .lowMemory
        }
        return hardware.physicalMemoryBytes >= 22_000_000_000 ? .maxPerformance : .balanced
    }

    var displayTitle: String {
        switch self {
        case .automatic: "Automatic"
        case .energyEfficient: "Energy Efficient"
        case .balanced: "Balanced"
        case .maxPerformance: "Maximum Performance"
        case .lowMemory: "Low Memory"
        }
    }

    var summaryDescription: String {
        switch self {
        case .automatic:
            "Adapts GPU memory, prefill batching, and cache limits to your Apple Silicon chip, thermal state, and power mode."
        case .energyEfficient:
            "Minimizes power draw, heat, and GPU memory pressure for quiet sustained sessions."
        case .balanced:
            "Strong throughput and responsive UI with safe unified memory headroom."
        case .maxPerformance:
            "Maximizes wired GPU memory and prefill throughput within safe Metal limits."
        case .lowMemory:
            "Conservative GPU cache and context window limits for memory-constrained devices."
        }
    }

    var defaultPrefillStepSize: Int {
        AppleSiliconHardwareProfile.recommendedPrefillStepSize(for: self)
    }

    var defaultKVBits: Int? {
        // Keep KV quantization strictly opt-in: several model architectures in mlx-swift-lm
        // call `KVCache.update` directly and trap on `QuantizedKVCache`.
        nil
    }

    var defaultKVScheme: String? {
        nil
    }

    var defaultMaxKVSize: Int? {
        AppleSiliconHardwareProfile.recommendedMaxKVSize(for: self)
    }

    var cacheLimitFraction: Double {
        AppleSiliconHardwareProfile.recommendedCacheLimitFraction(for: self)
    }
}

nonisolated struct GenerationSettings: Codable, Equatable, Sendable {
    static let temperatureRange = 0.0...2.0
    static let topPRange = 0.05...1.0
    static let topKRange = 0...500
    static let minPRange = 0.0...1.0
    static let maxOutputTokensRange = 64...8_192
    static let repetitionPenaltyRange = 1.0...3.0
    static let additivePenaltyRange = -2.0...2.0
    static let penaltyContextRange = 1...4_096
    static let maxKVSizeRange = 512...131_072
    static let prefillStepSizeRange = 64...4_096
    static let supportedKVBits: Set<Int> = [4, 8]
    static let supportedKVSchemes: Set<String> = ["affine8", "affine4", "turbo8v3", "turbo8v4", "varn4v2"]

    static let defaultTemperature = 0.7
    static let defaultTopP = 0.9
    static let defaultMaxOutputTokens = 1_024
    static let defaultRepetitionContextSize = 20
    static let defaultPresenceContextSize = 20
    static let defaultFrequencyContextSize = 20

    var temperature: Double
    var topP: Double
    var maxOutputTokens: Int
    var topK: Int?
    var minP: Double?
    var repetitionPenalty: Double?
    var repetitionContextSize: Int
    var presencePenalty: Double?
    var presenceContextSize: Int
    var frequencyPenalty: Double?
    var frequencyContextSize: Int
    var seed: UInt64?
    var performanceProfile: MLXPerformanceProfile
    var kvCacheBits: Int?
    var kvScheme: String?
    var maxKVSize: Int?
    var prefillStepSize: Int?

    var effectiveKVScheme: String? {
        if let kvScheme, !kvScheme.isEmpty { return kvScheme }
        if kvCacheBits != nil { return nil }
        return performanceProfile.defaultKVScheme
    }
    var enableThinking: Bool
    var stopSequences: [String]
    var jsonModeEnabled: Bool
    var jsonSchema: String
    var draftModelID: UUID?

    static let `default` = GenerationSettings()

    init(
        temperature: Double = defaultTemperature,
        topP: Double = defaultTopP,
        maxOutputTokens: Int = defaultMaxOutputTokens,
        topK: Int? = nil,
        minP: Double? = nil,
        repetitionPenalty: Double? = nil,
        repetitionContextSize: Int = defaultRepetitionContextSize,
        presencePenalty: Double? = nil,
        presenceContextSize: Int = defaultPresenceContextSize,
        frequencyPenalty: Double? = nil,
        frequencyContextSize: Int = defaultFrequencyContextSize,
        seed: UInt64? = nil,
        performanceProfile: MLXPerformanceProfile = .platformDefault,
        kvCacheBits: Int? = nil,
        kvScheme: String? = nil,
        maxKVSize: Int? = nil,
        prefillStepSize: Int? = nil,
        enableThinking: Bool = true,
        stopSequences: [String] = [],
        jsonModeEnabled: Bool = false,
        jsonSchema: String = "",
        draftModelID: UUID? = nil
    ) {
        self.temperature = Self.clamp(
            temperature,
            to: Self.temperatureRange,
            fallback: Self.defaultTemperature
        )
        self.topP = Self.clamp(topP, to: Self.topPRange, fallback: Self.defaultTopP)
        self.maxOutputTokens = min(
            max(maxOutputTokens, Self.maxOutputTokensRange.lowerBound),
            Self.maxOutputTokensRange.upperBound
        )
        self.topK = topK.map { min(max($0, Self.topKRange.lowerBound), Self.topKRange.upperBound) }
        self.minP = Self.clampOptional(minP, to: Self.minPRange)
        self.repetitionPenalty = Self.clampOptional(
            repetitionPenalty,
            to: Self.repetitionPenaltyRange
        )
        self.repetitionContextSize = min(
            max(repetitionContextSize, Self.penaltyContextRange.lowerBound),
            Self.penaltyContextRange.upperBound
        )
        self.presencePenalty = Self.clampOptional(
            presencePenalty,
            to: Self.additivePenaltyRange
        )
        self.presenceContextSize = min(
            max(presenceContextSize, Self.penaltyContextRange.lowerBound),
            Self.penaltyContextRange.upperBound
        )
        self.frequencyPenalty = Self.clampOptional(
            frequencyPenalty,
            to: Self.additivePenaltyRange
        )
        self.frequencyContextSize = min(
            max(frequencyContextSize, Self.penaltyContextRange.lowerBound),
            Self.penaltyContextRange.upperBound
        )
        self.seed = seed
        self.performanceProfile = performanceProfile
        self.kvCacheBits = kvCacheBits.flatMap { Self.supportedKVBits.contains($0) ? $0 : nil }
        self.kvScheme = kvScheme.flatMap { candidate in
            let normalized = candidate.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return Self.supportedKVSchemes.contains(normalized) ? normalized : nil
        }
        self.maxKVSize = maxKVSize.map {
            min(max($0, Self.maxKVSizeRange.lowerBound), Self.maxKVSizeRange.upperBound)
        }
        self.prefillStepSize = prefillStepSize.map {
            min(max($0, Self.prefillStepSizeRange.lowerBound), Self.prefillStepSizeRange.upperBound)
        }
        self.enableThinking = enableThinking
        self.stopSequences = Self.normalizedStopSequences(stopSequences)
        self.jsonModeEnabled = jsonModeEnabled
        self.jsonSchema = jsonSchema.trimmingCharacters(in: .whitespacesAndNewlines)
        self.draftModelID = draftModelID
    }

    var effectiveKVBits: Int? {
        kvCacheBits ?? performanceProfile.defaultKVBits
    }

    var effectiveMaxKVSize: Int? {
        maxKVSize ?? performanceProfile.defaultMaxKVSize
    }

    var effectivePrefillStepSize: Int {
        prefillStepSize ?? performanceProfile.defaultPrefillStepSize
    }

    var sanitized: GenerationSettings {
        GenerationSettings(
            temperature: temperature,
            topP: topP,
            maxOutputTokens: maxOutputTokens,
            topK: topK,
            minP: minP,
            repetitionPenalty: repetitionPenalty,
            repetitionContextSize: repetitionContextSize,
            presencePenalty: presencePenalty,
            presenceContextSize: presenceContextSize,
            frequencyPenalty: frequencyPenalty,
            frequencyContextSize: frequencyContextSize,
            seed: seed,
            performanceProfile: performanceProfile,
            kvCacheBits: kvCacheBits,
            kvScheme: kvScheme,
            maxKVSize: maxKVSize,
            prefillStepSize: prefillStepSize,
            enableThinking: enableThinking,
            stopSequences: stopSequences,
            jsonModeEnabled: jsonModeEnabled,
            jsonSchema: jsonSchema,
            draftModelID: draftModelID
        )
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            temperature: try container.decodeIfPresent(Double.self, forKey: .temperature)
                ?? Self.defaultTemperature,
            topP: try container.decodeIfPresent(Double.self, forKey: .topP)
                ?? Self.defaultTopP,
            maxOutputTokens: try container.decodeIfPresent(Int.self, forKey: .maxOutputTokens)
                ?? Self.defaultMaxOutputTokens,
            topK: try container.decodeIfPresent(Int.self, forKey: .topK),
            minP: try container.decodeIfPresent(Double.self, forKey: .minP),
            repetitionPenalty: try container.decodeIfPresent(Double.self, forKey: .repetitionPenalty),
            repetitionContextSize: try container.decodeIfPresent(Int.self, forKey: .repetitionContextSize)
                ?? Self.defaultRepetitionContextSize,
            presencePenalty: try container.decodeIfPresent(Double.self, forKey: .presencePenalty),
            presenceContextSize: try container.decodeIfPresent(Int.self, forKey: .presenceContextSize)
                ?? Self.defaultPresenceContextSize,
            frequencyPenalty: try container.decodeIfPresent(Double.self, forKey: .frequencyPenalty),
            frequencyContextSize: try container.decodeIfPresent(Int.self, forKey: .frequencyContextSize)
                ?? Self.defaultFrequencyContextSize,
            seed: try container.decodeIfPresent(UInt64.self, forKey: .seed),
            performanceProfile: try container.decodeIfPresent(
                MLXPerformanceProfile.self,
                forKey: .performanceProfile
            ) ?? .platformDefault,
            kvCacheBits: try container.decodeIfPresent(Int.self, forKey: .kvCacheBits),
            kvScheme: try container.decodeIfPresent(String.self, forKey: .kvScheme),
            maxKVSize: try container.decodeIfPresent(Int.self, forKey: .maxKVSize),
            prefillStepSize: try container.decodeIfPresent(Int.self, forKey: .prefillStepSize),
            enableThinking: try container.decodeIfPresent(Bool.self, forKey: .enableThinking) ?? true,
            stopSequences: try container.decodeIfPresent([String].self, forKey: .stopSequences) ?? [],
            jsonModeEnabled: try container.decodeIfPresent(Bool.self, forKey: .jsonModeEnabled) ?? false,
            jsonSchema: try container.decodeIfPresent(String.self, forKey: .jsonSchema) ?? "",
            draftModelID: try container.decodeIfPresent(UUID.self, forKey: .draftModelID)
        )
    }

    private enum CodingKeys: String, CodingKey {
        case temperature
        case topP
        case maxOutputTokens
        case topK
        case minP
        case repetitionPenalty
        case repetitionContextSize
        case presencePenalty
        case presenceContextSize
        case frequencyPenalty
        case frequencyContextSize
        case seed
        case performanceProfile
        case kvCacheBits
        case kvScheme
        case maxKVSize
        case prefillStepSize
        case enableThinking
        case stopSequences
        case jsonModeEnabled
        case jsonSchema
        case draftModelID
    }

    private static func normalizedStopSequences(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in raw {
            let trimmed = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            result.append(trimmed)
            if result.count >= 8 { break }
        }
        return result
    }

    private static func clamp(
        _ value: Double,
        to range: ClosedRange<Double>,
        fallback: Double
    ) -> Double {
        guard value.isFinite else { return fallback }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    private static func clampOptional(
        _ value: Double?,
        to range: ClosedRange<Double>
    ) -> Double? {
        guard let value, value.isFinite else { return nil }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}
