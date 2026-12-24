import SwiftUI

/// Model picker pill shown inside the composer: choose, load or unload a model and toggle thinking.
struct ComposerModelMenu: View {
    let selectedModel: LocalModel?
    let conversationModelName: String?
    let models: [LocalModel]
    let isDisabled: Bool
    let isModelLoaded: Bool
    let isLoadingModel: Bool
    let liveTokensPerSecond: Double?
    let isThinkingEnabled: Bool
    let onToggleThinking: () -> Void
    let onSelectModel: (LocalModel) -> Void
    let onLoadModel: () -> Void
    let onUnloadModel: () -> Void
    let onOpenModels: () -> Void
    let onOpenDiscover: (() -> Void)?

    @Environment(\.locale) private var locale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        Menu {
            if !models.isEmpty {
                Section("Models") {
                    ForEach(models) { model in
                        Button {
                            onSelectModel(model)
                        } label: {
                            Label(
                                model.name,
                                systemImage: model.id == selectedModel?.id ? "checkmark" : (model.kind == .vision ? "eye" : "cpu")
                            )
                        }
                    }
                }
            }

            Section {
                if isModelLoaded {
                    Button("Unload Model", systemImage: "eject", action: onUnloadModel)
                } else if selectedModel != nil, !isLoadingModel {
                    Button("Load Model", systemImage: "arrow.down.circle", action: onLoadModel)
                }
                Toggle(isOn: Binding(get: { isThinkingEnabled }, set: { _ in onToggleThinking() })) {
                    Label("Thinking", systemImage: "sparkles")
                }
            }

            Section {
                Button("Manage Models", systemImage: "square.stack.3d.up", action: onOpenModels)
                if let onOpenDiscover {
                    Button("Browse Hugging Face", systemImage: "globe", action: onOpenDiscover)
                }
            }
        } label: {
            HStack(spacing: 6) {
                if isLoadingModel {
                    ProgressView()
                        .controlSize(.mini)
                } else if let name = selectedModel?.name ?? conversationModelName {
                    ModelFamilyIcon(repositoryID: name, size: 18)
                }
                if !isLoadingModel, isModelLoaded || (selectedModel == nil && conversationModelName == nil && horizontalSizeClass != .compact) {
                    Image(systemName: isModelLoaded ? "checkmark.circle.fill" : "cpu")
                        .foregroundStyle(isModelLoaded ? LocalMLXTheme.successTint : .secondary)
                }
                title
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let liveTokensPerSecond, liveTokensPerSecond > 0 {
                    Text("\(liveTokensPerSecond.formatted(.number.precision(.fractionLength(1)).locale(locale))) tok/s")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(LocalMLXTheme.subtleFill, in: Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .disabled(isDisabled)
        .accessibilityHint("Choose a model for this conversation.")
    }

    private var title: Text {
        if let selectedModel {
            Text(selectedModel.name)
        } else if let conversationModelName {
            Text(conversationModelName)
        } else {
            Text("Choose a model")
        }
    }
}

#Preview("Model Menu") {
    ComposerModelMenu(
        selectedModel: nil,
        conversationModelName: nil,
        models: [],
        isDisabled: false,
        isModelLoaded: false,
        isLoadingModel: false,
        liveTokensPerSecond: nil,
        isThinkingEnabled: true,
        onToggleThinking: {},
        onSelectModel: { _ in },
        onLoadModel: {},
        onUnloadModel: {},
        onOpenModels: {},
        onOpenDiscover: nil
    )
    .padding()
}
