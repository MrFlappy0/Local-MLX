import SwiftUI

/// Whether a model should fit this device, as a symbol and words.
struct FitVerdictLabel: View {
    let weightBytes: Int64?
    var kvCacheBytesPerToken: Int64?
    @Environment(\.locale) private var locale

    var body: some View {
        let fit = ModelCenterCatalogPolicy.memoryFit(
            weightBytes: weightBytes,
            kvCacheBytesPerToken: kvCacheBytesPerToken,
            physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory
        )
        Label(localizedString(String.LocalizationValue(fit.titleKey), locale: locale), systemImage: symbol(fit))
            .foregroundStyle(tint(fit))
    }

    private func symbol(_ fit: ModelMemoryFit) -> String {
        switch fit {
        case .likelyFits: "checkmark.circle"
        case .tight: "exclamationmark.circle"
        case .mayExceed: "xmark.circle"
        case .unknown: "questionmark.circle"
        }
    }

    private func tint(_ fit: ModelMemoryFit) -> Color {
        switch fit {
        case .likelyFits: LocalMLXTheme.successTint
        case .tight: LocalMLXTheme.warningTint
        case .mayExceed: LocalMLXTheme.dangerTint
        case .unknown: LocalMLXTheme.Ink.secondary
        }
    }
}
