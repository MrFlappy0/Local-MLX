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
                VStack(alignment: .leading, spacing: 24) {
                    pageHeading
                    deviceSummary
                    useCasePicker
                    recommendationSummary
                }
                .frame(maxWidth: 820, alignment: .leading)
                .padding(28)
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
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 600, idealWidth: 780, minHeight: 600, idealHeight: 720)
        #endif
    }

    private var pageHeading: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("MODEL FINDER", systemImage: "sparkles.rectangle.stack")
                .font(.caption.weight(.semibold))
                .tracking(1.1)
                .foregroundStyle(LocalMLXTheme.accent)
            Text("Find a model for your device")
                .font(.largeTitle.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
            Text("Tell us what you want to do. We’ll prepare a focused catalog search using your device’s memory as a rough guide.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var deviceSummary: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("This Device", systemImage: "memorychip")
                .font(.headline)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 28) {
                    LabeledContent("Unified memory", value: memoryLabel)
                    LabeledContent("Suggested weight size", value: weightLimitLabel)
                }
                VStack(alignment: .leading, spacing: 8) {
                    LabeledContent("Unified memory", value: memoryLabel)
                    LabeledContent("Suggested weight size", value: weightLimitLabel)
                }
            }

            Text("These are planning estimates, not a guarantee. A model’s architecture, context length, and other open apps affect whether it loads comfortably.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 16)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.outline.frame(height: 1)
        }
    }

    private var useCasePicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What will you use it for?")
                .font(.headline)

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
                Text("The actual context limit comes from each model. We’ll show an estimate only when the model configuration provides enough information.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 4)
    }

    private var actionBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Search suggestion")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(recommendedSearchQuery)
                    .font(.subheadline.weight(.medium).monospaced())
                    .textSelection(.enabled)
            }
            Spacer(minLength: 12)
            Button("Find Compatible Models") {
                onFindModels(selectedUseCase.modelKind, recommendedSearchQuery)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 16)
        .background(LocalMLXTheme.cardBackground)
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
            .background(isSelected ? LocalMLXTheme.accentWash : LocalMLXTheme.surface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(isSelected ? LocalMLXTheme.accent.opacity(0.55) : LocalMLXTheme.outline, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint("Select this use case for the suggested catalog search.")
    }
}
