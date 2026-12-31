import SwiftUI

/// The line gauge of a model row: outlined from an estimate, solid once the model is measured.
struct ModelRowGauge: View {
    private let scale: MemoryScale
    private let isMeasured: Bool
    private let spokenValue: String
    private let showsWarningSymbol: Bool

    /// What the device offers, read once for every row.
    private static let device = MemoryReading(
        snapshot: MLXMemorySnapshot(
            activeBytes: 0, cacheBytes: 0, peakBytes: 0,
            recommendedMaxBytes: MLXDeviceGate.maxRecommendedWorkingSetBytes(), modelBytes: nil
        ),
        isModelLoaded: false
    )

    /// Nil without a known size. The warning follows `ModelCenterCatalogPolicy.memoryFit`,
    /// so a row never disagrees with the verdict of the model's detail. The tick of an estimate
    /// is the budget that verdict is read against. `showsWarningSymbol` is off where the row
    /// already says the verdict in words, so gauges keep one width.
    init?(weightBytes: Int64?, kvCacheBytesPerToken: Int64? = nil, showsWarningSymbol: Bool = true) {
        guard let estimate = ModelCenterCatalogPolicy.estimatedRequiredRAMBytes(
            weightBytes: weightBytes, kvCacheBytesPerToken: kvCacheBytesPerToken
        ) else { return nil }
        let fit = ModelCenterCatalogPolicy.memoryFit(
            weightBytes: weightBytes,
            kvCacheBytesPerToken: kvCacheBytesPerToken,
            physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory
        )
        var estimated = MemoryScale(
            estimatedBytes: estimate,
            physicalBytes: Self.device.physicalBytes,
            limitBytes: ModelCenterCatalogPolicy.planningBudgetBytes(
                physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory
            )
        )
        estimated.isOverLimit = fit == .mayExceed
        scale = estimated
        isMeasured = false
        self.showsWarningSymbol = showsWarningSymbol
        spokenValue = localizedString(String.LocalizationValue(fit.titleKey))
            + ", " + formattedBytes(estimate, style: .memory)
    }

    init(measured reading: MemoryReading) {
        scale = MemoryScale(reading)
        isMeasured = true
        showsWarningSymbol = true
        spokenValue = reading.accessibilitySummary
    }

    var body: some View {
        HStack(spacing: LocalMLXTheme.Spacing.xs) {
            MemoryGauge(scale: scale, size: .line)
                .frame(maxWidth: 240)
            // A symbol, so the warning does not rest on colour alone.
            if showsWarningSymbol, scale.isOverLimit {
                Image(systemName: isMeasured ? "exclamationmark.triangle" : "xmark.circle")
                    .font(.caption2)
                    .foregroundStyle(LocalMLXTheme.dangerTint)
            }
        }
        .padding(.vertical, LocalMLXTheme.Spacing.xs)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenValue)
    }
}
