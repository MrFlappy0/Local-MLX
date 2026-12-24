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
            HStack(spacing: 12) {
                ModelFamilyIcon(repositoryID: recommendation.id, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: recommendation.name)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("\(recommendation.useCase.title) · about \(recommendation.approximateGigabytes, format: .number.precision(.fractionLength(0...1))) GB")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: installedNames.contains(recommendation.id) ? "checkmark.circle.fill" : "chevron.forward")
                    .foregroundStyle(installedNames.contains(recommendation.id) ? Color.green : Color.secondary)
                    .accessibilityLabel(installedNames.contains(recommendation.id) ? Text("Installed") : Text(verbatim: ""))
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
