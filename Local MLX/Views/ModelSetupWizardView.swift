import SwiftUI

/// Helps the user form a device-aware catalog search without downloading anything.
struct ModelSetupWizardView: View {
    let onFindModels: (LocalModelKind, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var selectedUseCase: ModelSetupUseCase = .quickChat

    private let physicalMemoryBytes = ModelSetupAdvisor.physicalMemoryBytes

    private var memoryLabel: String {
        ByteCountFormatter.string(
            fromByteCount: Int64(clamping: physicalMemoryBytes),
            countStyle: .memory
        )
    }

    private var weightLimitLabel: String {
        guard let bytes = ModelSetupAdvisor.conservativeWeightLimitBytes(
            physicalMemoryBytes: physicalMemoryBytes
        ) else {
            return localizedString("Unavailable", locale: locale)
        }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private var recommendedSearchQuery: String {
        ModelSetupAdvisor.searchQuery(
            for: selectedUseCase,
            physicalMemoryBytes: physicalMemoryBytes
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.xl) {
                    LocalMLXPageHeader(
                        "Find a Model for Your Device",
                        subtitle: "Pick what you want to do. Local MLX prepares a focused Hugging Face catalog search using your unified memory as a rough planning guide."
                    )

                    deviceSummary
                    useCasePicker
                    recommendationSummary
                    DeviceRecommendationsSection(useCase: selectedUseCase) { recommendation in
                        onFindModels(recommendation.useCase.modelKind, recommendation.name)
                    }
                }
                .frame(maxWidth: LocalMLXTheme.contentWidth, alignment: .leading)
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    Divider()
                    actionBar
                }
            }
            .background(LocalMLXTheme.canvasBackground)
            .localizedNavigationTitle("Model Finder")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, idealWidth: 740, minHeight: 560, idealHeight: 680)
        #endif
    }

    private var deviceSummary: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            LocalMLXSectionHeader("This Device", subtitle: "Unified memory and conservative planning estimates")

            LocalMLXFlowLayout(spacing: 8, lineSpacing: 8) {
                LocalMLXMetricBadge(
                    text: "\(localizedString("Unified memory", locale: locale)): \(memoryLabel)",
                    symbol: "memorychip"
                )
                LocalMLXMetricBadge(
                    text: "\(localizedString("Suggested max weights (est.)", locale: locale)): \(weightLimitLabel)",
                    symbol: "internaldrive",
                    tint: LocalMLXTheme.accent
                )
            }

            LocalMLXInlineNotice(
                tone: .info,
                title: "Planning Estimate Only",
                message: localizedString("Memory limits are planning estimates, not an MLX load guarantee. Model architecture, context length, and other running apps determine actual memory headroom.", locale: locale)
            )
        }
    }

    private var useCasePicker: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            LocalMLXSectionHeader("What Will You Use It For?")

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                ForEach(ModelSetupUseCase.allCases) { useCase in
                    useCaseCard(useCase)
                }
            }
        }
    }

    private var recommendationSummary: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "text.alignleft")
                .foregroundStyle(LocalMLXTheme.accent)
                .frame(width: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Suggested context goal: \(selectedUseCase.suggestedContextTokens.formatted()) tokens")
                    .font(.subheadline.weight(.semibold))
                Text("Actual context limits come from each model's configuration. An estimate is shown in the catalog only when the repository provides enough metadata.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
    }

    private var actionBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                suggestionLabel
                Spacer(minLength: 12)
                findButton
            }

            VStack(alignment: .leading, spacing: 10) {
                suggestionLabel
                findButton
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(LocalMLXTheme.cardBackground)
    }

    private var suggestionLabel: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Search suggestion")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(recommendedSearchQuery)
                .font(.subheadline.weight(.medium).monospaced())
                .textSelection(.enabled)
        }
    }

    private var findButton: some View {
        Button("Find Compatible Models") {
            onFindModels(selectedUseCase.modelKind, recommendedSearchQuery)
        }
        .buttonStyle(.borderedProminent)
        .tint(LocalMLXTheme.accent)
        .controlSize(.large)
        .keyboardShortcut(.defaultAction)
    }

    private func useCaseCard(_ useCase: ModelSetupUseCase) -> some View {
        let isSelected = selectedUseCase == useCase
        return Button {
            selectedUseCase = useCase
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isSelected ? LocalMLXTheme.accent : Color.secondary)
                    .padding(.top, 2)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 5) {
                    Text(useCase.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(useCase.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .padding(15)
            .frame(maxWidth: .infinity, minHeight: 94, alignment: .leading)
            .background(isSelected ? LocalMLXTheme.accentWash : LocalMLXTheme.cardBackground, in: RoundedRectangle(cornerRadius: LocalMLXTheme.cardCornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: LocalMLXTheme.cardCornerRadius, style: .continuous)
                    .strokeBorder(isSelected ? LocalMLXTheme.accentOutline : LocalMLXTheme.outline, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint("Select this use case for the suggested catalog search.")
    }
}
