import Foundation

nonisolated enum GenerationTokenCountSource: String, Codable, Equatable, Sendable {
    case model
    case tokenizerEstimate
}

nonisolated struct GenerationMetrics: Codable, Equatable, Sendable {
    /// Elapsed wall-clock time from starting the request to the first visible output event.
    let timeToFirstToken: TimeInterval?
    let generatedTokenCount: Int?
    /// Time spent producing output after the first event, when available.
    let generationDuration: TimeInterval?
    let tokensPerSecond: Double?
    let tokenCountSource: GenerationTokenCountSource?
    let promptTokenCount: Int?
    let cachedPromptTokenCount: Int?
    let promptDuration: TimeInterval?
    let promptTokensPerSecond: Double?
    let peakMemoryBytes: Int?
    let reasoningTokenCount: Int?
    let speculativeAcceptanceRate: Double?
    /// The reply stopped because it reached the maximum output length.
    var hitOutputLimit: Bool?

    var usesEstimatedTokenCount: Bool {
        tokenCountSource == .tokenizerEstimate
    }

    /// Extremely short bursts (e.g., <16 tokens or <250ms) distort steady-state decode tok/s.
    var isSustainedMeasurement: Bool {
        (generatedTokenCount ?? 0) >= 16 && (generationDuration ?? 0) >= 0.25
    }

    /// A reply delivered in one burst has no meaningful speed.
    private static let minimumRateDuration: TimeInterval = 0.05

    init(
        timeToFirstToken: TimeInterval?,
        generatedTokenCount: Int?,
        generationDuration: TimeInterval?,
        tokenCountSource: GenerationTokenCountSource?,
        promptTokenCount: Int? = nil,
        cachedPromptTokenCount: Int? = nil,
        promptDuration: TimeInterval? = nil,
        peakMemoryBytes: Int? = nil,
        reasoningTokenCount: Int? = nil,
        speculativeAcceptanceRate: Double? = nil
    ) {
        self.timeToFirstToken = Self.validDuration(timeToFirstToken)
        self.generatedTokenCount = generatedTokenCount.map { max(0, $0) }
        self.generationDuration = Self.validDuration(generationDuration)
        self.tokenCountSource = tokenCountSource
        self.promptTokenCount = promptTokenCount.map { max(0, $0) }
        self.cachedPromptTokenCount = cachedPromptTokenCount.map { max(0, $0) }
        self.promptDuration = Self.validDuration(promptDuration)
        self.peakMemoryBytes = peakMemoryBytes.flatMap { $0 > 0 ? $0 : nil }
        self.reasoningTokenCount = reasoningTokenCount.map { max(0, $0) }
        self.speculativeAcceptanceRate = Self.validRatio(speculativeAcceptanceRate)

        if let generatedTokenCount,
           generatedTokenCount > 0,
           let generationDuration,
           generationDuration.isFinite,
           generationDuration >= Self.minimumRateDuration {
            let rate = Double(generatedTokenCount) / generationDuration
            self.tokensPerSecond = rate.isFinite && rate > 0 ? rate : nil
        } else {
            self.tokensPerSecond = nil
        }

        if let promptTokenCount,
           promptTokenCount > 0,
           let promptDuration,
           promptDuration.isFinite,
           promptDuration > 0 {
            let rate = Double(promptTokenCount) / promptDuration
            self.promptTokensPerSecond = rate.isFinite && rate > 0 ? rate : nil
        } else {
            self.promptTokensPerSecond = nil
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedCount = try container.decodeIfPresent(Int.self, forKey: .generatedTokenCount)
        let safeCount = decodedCount.map { max(0, $0) }
        let decodedRate = try container.decodeIfPresent(Double.self, forKey: .tokensPerSecond)
        let decodedPromptCount = try container.decodeIfPresent(Int.self, forKey: .promptTokenCount)
        let safePromptCount = decodedPromptCount.map { max(0, $0) }
        let decodedPromptRate = try container.decodeIfPresent(Double.self, forKey: .promptTokensPerSecond)
        let decodedPeakMemory = try container.decodeIfPresent(Int.self, forKey: .peakMemoryBytes)
        let decodedReasoningTokens = try container.decodeIfPresent(Int.self, forKey: .reasoningTokenCount)
        let decodedAcceptance = try container.decodeIfPresent(Double.self, forKey: .speculativeAcceptanceRate)

        timeToFirstToken = Self.validDuration(
            try container.decodeIfPresent(TimeInterval.self, forKey: .timeToFirstToken)
        )
        generatedTokenCount = safeCount
        generationDuration = Self.validDuration(
            try container.decodeIfPresent(TimeInterval.self, forKey: .generationDuration)
        )
        tokensPerSecond = (safeCount ?? 0) > 0
            && decodedRate?.isFinite == true
            && (decodedRate ?? 0) > 0
            && (generationDuration.map { $0 >= Self.minimumRateDuration } ?? true)
            ? decodedRate
            : nil
        tokenCountSource = try container.decodeIfPresent(
            GenerationTokenCountSource.self,
            forKey: .tokenCountSource
        )
        promptTokenCount = safePromptCount
        cachedPromptTokenCount = try container.decodeIfPresent(Int.self, forKey: .cachedPromptTokenCount)
            .map { max(0, $0) }
        promptDuration = Self.validDuration(
            try container.decodeIfPresent(TimeInterval.self, forKey: .promptDuration)
        )
        promptTokensPerSecond = (safePromptCount ?? 0) > 0
            && decodedPromptRate?.isFinite == true
            && (decodedPromptRate ?? 0) > 0
            ? decodedPromptRate
            : nil
        peakMemoryBytes = decodedPeakMemory.flatMap { $0 > 0 ? $0 : nil }
        reasoningTokenCount = decodedReasoningTokens.map { max(0, $0) }
        speculativeAcceptanceRate = Self.validRatio(decodedAcceptance)
        hitOutputLimit = try container.decodeIfPresent(Bool.self, forKey: .hitOutputLimit)
    }

    private enum CodingKeys: String, CodingKey {
        case timeToFirstToken
        case generatedTokenCount
        case generationDuration
        case tokensPerSecond
        case tokenCountSource
        case promptTokenCount
        case cachedPromptTokenCount
        case promptDuration
        case promptTokensPerSecond
        case peakMemoryBytes
        case reasoningTokenCount
        case speculativeAcceptanceRate
        case hitOutputLimit
    }

    private static func validDuration(_ duration: TimeInterval?) -> TimeInterval? {
        guard let duration, duration.isFinite, duration >= 0 else { return nil }
        return duration
    }

    private static func validRatio(_ ratio: Double?) -> Double? {
        guard let ratio, ratio.isFinite, ratio >= 0, ratio <= 1 else { return nil }
        return ratio
    }
}
