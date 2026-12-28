import Foundation

nonisolated enum ModelSetupUseCase: String, CaseIterable, Identifiable, Sendable {
    case quickChat
    case coding
    case documents
    case vision

    var id: String { rawValue }

    var title: String {
        switch self {
        case .quickChat: localizedString("Quick conversations")
        case .coding: localizedString("Coding help")
        case .documents: localizedString("Document analysis")
        case .vision: localizedString("Image understanding")
        }
    }

    var detail: String {
        switch self {
        case .quickChat: localizedString("Choose a smaller model for responsive everyday chats.")
        case .coding: localizedString("Look for an instruction model tuned for code.")
        case .documents: localizedString("Look for an instruction model that follows longer references well.")
        case .vision: localizedString("Choose a vision model to ask questions about images.")
        }
    }

    var searchKeyword: String {
        switch self {
        case .quickChat, .documents: "instruct"
        case .coding: "coder"
        case .vision: "vision"
        }
    }

    var modelKind: LocalModelKind {
        self == .vision ? .vision : .text
    }

    var suggestedContextTokens: Int {
        switch self {
        case .quickChat: 4_096
        case .coding: 8_192
        case .documents: 16_384
        case .vision: 4_096
        }
    }
}

nonisolated enum ModelExecutionPlatform: Sendable {
    case macOS
    case iOS

    static var current: ModelExecutionPlatform {
        #if os(iOS)
        .iOS
        #else
        .macOS
        #endif
    }

    var workingMemoryFraction: Double {
        switch self {
        case .macOS: 0.55
        case .iOS: 0.40
        }
    }

    var recommendationMemoryScale: Double {
        switch self {
        case .macOS: 1
        case .iOS: 0.75
        }
    }
}

nonisolated enum ModelSetupAdvisor {
    static var physicalMemoryBytes: UInt64 {
        ProcessInfo.processInfo.physicalMemory
    }

    static func conservativeWeightLimitBytes(
        physicalMemoryBytes: UInt64,
        platform: ModelExecutionPlatform = .current
    ) -> Int64? {
        guard physicalMemoryBytes > 0 else { return nil }
        let estimate = Double(physicalMemoryBytes) * platform.workingMemoryFraction * 0.70 / 1.5
        guard estimate.isFinite, estimate > 0, estimate <= Double(Int64.max) else { return nil }
        return Int64(estimate)
    }

    static func searchQuery(
        for useCase: ModelSetupUseCase,
        physicalMemoryBytes: UInt64,
        platform: ModelExecutionPlatform = .current
    ) -> String {
        let memoryGB = Double(physicalMemoryBytes) / 1_073_741_824 * platform.recommendationMemoryScale
        let sizeHint: String
        switch memoryGB {
        case ..<12: sizeHint = "1B"
        case ..<24: sizeHint = "3B"
        case ..<40: sizeHint = "7B"
        case ..<80: sizeHint = "14B"
        default: sizeHint = "30B"
        }
        return "\(sizeHint) \(useCase.searchKeyword)"
    }

    static func estimatedUsableContextTokens(
        maximumContextTokens: Int?,
        weightBytes: Int64?,
        kvCacheBytesPerToken: Int64?,
        physicalMemoryBytes: UInt64,
        platform: ModelExecutionPlatform = .current
    ) -> Int? {
        guard let maximumContextTokens,
              let weightBytes,
              let kvCacheBytesPerToken,
              maximumContextTokens > 0,
              weightBytes > 0,
              kvCacheBytesPerToken > 0,
              physicalMemoryBytes > 0
        else {
            return nil
        }

        // This is a conservative planning estimate, not an MLX load guarantee.
        // The catalog's working-set multiplier already accounts for conversion
        // overhead; this budget reserves a portion for the KV cache.
        let safeBudget = Double(physicalMemoryBytes) * platform.workingMemoryFraction
        let estimatedWeightsResident = Double(weightBytes) * 1.20
        let cacheBudget = safeBudget - estimatedWeightsResident
        guard cacheBudget > 0 else { return nil }

        let estimatedTokens = cacheBudget / Double(kvCacheBytesPerToken)
        guard estimatedTokens.isFinite, estimatedTokens >= 1_024 else { return nil }
        let bounded = min(Double(maximumContextTokens), estimatedTokens)
        let roundedToThousand = Int(bounded / 1_024) * 1_024
        return roundedToThousand >= 1_024 ? roundedToThousand : nil
    }
}
