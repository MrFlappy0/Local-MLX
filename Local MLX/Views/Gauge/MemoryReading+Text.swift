import SwiftUI

/// How a memory reading is worded, the same way everywhere.
extension MemoryReading {
    var physicalText: String { formattedBytes(nominalPhysicalBytes, style: .memory) }
    var usedText: String { formattedBytes(usedBytes, style: .memory) }

    /// "5.2 GB of 16 GB", or the device's memory alone when nothing is measured.
    var summary: String {
        switch phase {
        case .unavailable, .systemManaged: physicalText
        case .noModel, .loading, .loaded, .overLimit:
            usedBytes > 0 ? localizedString("\(usedText) of \(physicalText)") : physicalText
        }
    }

    /// Everything the gauge draws, for VoiceOver.
    var accessibilitySummary: String {
        var parts = [summary]
        if weightsBytes > 0 {
            parts.append(localizedString("Weights") + " " + formattedBytes(weightsBytes, style: .memory))
        }
        if workingBytes > 0 {
            parts.append(localizedString("Working Memory") + " " + formattedBytes(workingBytes, style: .memory))
        }
        if let limitBytes {
            parts.append(localizedString("GPU Limit") + " " + formattedBytes(limitBytes, style: .memory))
        }
        return parts.joined(separator: ", ")
    }
}

extension MemoryReading {
    /// Sample values for previews: a 16 GB Mac with an 8B model.
    static func sample(_ phase: Phase) -> MemoryReading {
        let megabyte = 1_048_576
        let isEmpty = phase == .noModel || phase == .systemManaged
        let weights = isEmpty ? 0 : (phase == .overLimit ? 11_800 : 4_700) * megabyte
        let working = isEmpty ? 0 : (phase == .overLimit ? 900 : 620) * megabyte
        return MemoryReading(
            snapshot: phase == .unavailable ? nil : MLXMemorySnapshot(
                activeBytes: weights + working,
                cacheBytes: isEmpty ? 0 : 410 * megabyte,
                peakBytes: weights + working,
                recommendedMaxBytes: 12_288 * megabyte,
                modelBytes: isEmpty ? nil : weights
            ),
            physicalBytes: 17_179_869_184,
            isModelLoaded: phase != .noModel,
            isLoading: phase == .loading,
            isAppleModel: phase == .systemManaged
        )
    }
}
