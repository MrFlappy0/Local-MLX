import Foundation

/// Refuses to load weights that would likely exhaust unified memory.
nonisolated enum ModelLoadingGuardrail: String, CaseIterable, Identifiable, Sendable {
    case off
    case relaxed
    case balanced
    case strict
    case custom

    static let defaultGuardrail = ModelLoadingGuardrail.relaxed
    static let defaultCustomGigabytes = 8

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .off: "Off (not recommended)"
        case .relaxed: "Relaxed"
        case .balanced: "Balanced"
        case .strict: "Strict"
        case .custom: "Custom"
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .off: "No precautions against system overload"
        case .relaxed: "Mild precautions against system overload"
        case .balanced: "Moderate precautions against system overload"
        case .strict: "Strong precautions against system overload"
        case .custom: "Set your own maximum model size"
        }
    }

    /// The largest weights allowed on disk, or `nil` when nothing is enforced.
    func maximumWeightBytes(
        physicalMemoryBytes: UInt64 = ProcessInfo.processInfo.physicalMemory,
        platform: ModelExecutionPlatform = .current,
        customGigabytes: Int = defaultCustomGigabytes
    ) -> Int64? {
        let fraction: Double
        switch self {
        case .off: return nil
        case .custom: return Int64(max(customGigabytes, 1)) << 30
        case .relaxed: fraction = platform == .macOS ? 0.80 : 0.65
        case .balanced: fraction = platform == .macOS ? 0.65 : 0.55
        case .strict: fraction = platform == .macOS ? 0.50 : 0.45
        }
        // Loaded weights take roughly 1.2 times their size on disk.
        return Int64(Double(physicalMemoryBytes) * fraction / 1.2)
    }

    /// A message explaining why the model at `directoryURL` must not be loaded, if it must not.
    static func refusal(forModelAt directoryURL: URL, defaults: UserDefaults = .standard) -> String? {
        // Said before the chat is saved and the previous model released.
        guard MLXDeviceGate.hasMetalDevice else {
            return LocalChatEngineError.unsupportedDevice.errorDescription
        }
        let guardrail = defaults.string(forKey: LocalMLXPreferenceKeys.modelLoadingGuardrail)
            .flatMap(ModelLoadingGuardrail.init(rawValue:)) ?? defaultGuardrail
        let storedCustom = defaults.integer(forKey: LocalMLXPreferenceKeys.guardrailCustomGigabytes)
        guard let limit = guardrail.maximumWeightBytes(
            customGigabytes: storedCustom > 0 ? storedCustom : defaultCustomGigabytes
        ) else { return nil }

        let weights = weightBytes(at: directoryURL)
        guard weights > limit else { return nil }
        let size = formattedBytes(weights, style: .memory)
        let maximum = formattedBytes(limit, style: .memory)
        return localizedString("This model (\(size)) is above your loading limit (\(maximum)). Choose a smaller model or change the guardrail in Settings.")
    }

    static func weightBytes(at directoryURL: URL) -> Int64 {
        let weightExtensions: Set = ["safetensors", "mlx", "npz"]
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.fileSizeKey]
        )) ?? []
        return files
            .filter { weightExtensions.contains($0.pathExtension.lowercased()) }
            .reduce(0) { total, url in
                let size = try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.fileSizeKey]).fileSize
                return total + Int64(size ?? 0)
            }
    }
}
