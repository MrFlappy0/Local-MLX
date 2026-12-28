import SwiftUI

/// Picks that fit the current device, optionally narrowed to one use case.
struct DeviceRecommendationsSection: View {
    var useCase: ModelSetupUseCase?
    var installedNames: Set<String> = []
    let onSelect: (RecommendedModel) -> Void

    private var recommendations: [RecommendedModel] {
        DeviceModelRecommendations.models().filter { useCase == nil || $0.useCase == useCase }
    }

    private var title: LocalizedStringKey {
        #if os(macOS)
        "Recommended for this Mac"
        #else
        UIDevice.current.userInterfaceIdiom == .pad ? "Recommended for this iPad" : "Recommended for this iPhone"
        #endif
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            ForEach(recommendations) { recommendation in
                row(recommendation)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func row(_ recommendation: RecommendedModel) -> some View {
        Button {
            onSelect(recommendation)
        } label: {
            ModelRow(repositoryID: recommendation.id, title: recommendation.name, iconSize: 32) {
                Text("\(recommendation.useCase.title) · about \(recommendation.approximateGigabytes, format: .number.precision(.fractionLength(0...1))) GB")
                    .foregroundStyle(.secondary)
            } accessory: {
                if installedNames.contains(recommendation.id) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Installed")
                } else {
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
