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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// With very large text on iPhone, a cut name says less than the model's icon alone.
    private var showsOnlyIcon: Bool {
        dynamicTypeSize.isAccessibilitySize && horizontalSizeClass == .compact
            && !isAppleModelSelected && (selectedModel?.name ?? conversationModelName) != nil
    }

    var body: some View {
        Menu {
            Section("Models") {
                appleModelButton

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

            Section {
                if isModelLoaded, !isAppleModelSelected {
                    Button("Unload Model", systemImage: "eject", action: onUnloadModel)
                } else if !isModelLoaded, selectedModel != nil, !isLoadingModel {
                    Button("Load Model", systemImage: "arrow.down.circle", action: onLoadModel)
                }
                Toggle(isOn: Binding(get: { isThinkingEnabled && !isAppleModelSelected }, set: { _ in onToggleThinking() })) {
                    Label("Thinking", systemImage: "sparkles")
                }
                .disabled(isAppleModelSelected)
            }

            Section {
                Button("Manage Models", systemImage: "square.stack.3d.up", action: onOpenModels)
                if let onOpenDiscover {
                    Button("Discover Models", systemImage: "globe", action: onOpenDiscover)
                }
            }
        } label: {
            HStack(spacing: 6) {
                if isLoadingModel {
                    ProgressView()
                        .controlSize(.mini)
                } else if isAppleModelSelected {
                    // The name already says Apple; iPhone keeps the room for it.
                    if horizontalSizeClass != .compact {
                        Image(systemName: "apple.logo")
                    }
                } else if let name = selectedModel?.name ?? conversationModelName {
                    ModelFamilyIcon(repositoryID: name, size: 18)
                }
                // A quiet dot says the model is in memory.
                if isModelLoaded, !isLoadingModel, !isAppleModelSelected, horizontalSizeClass != .compact {
                    Circle()
                        .fill(LocalMLXTheme.successTint)
                        .frame(width: 6, height: 6)
                        .accessibilityHidden(true)
                }
                if !showsOnlyIcon {
                    title
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .truncationMode(.tail)
                }
                // No room on iPhone; the speed is already shown under each reply.
                if horizontalSizeClass != .compact, let liveTokensPerSecond, liveTokensPerSecond > 0 {
                    Text("\(liveTokensPerSecond.formatted(.number.precision(.fractionLength(1)).locale(locale))) tok/s")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                if horizontalSizeClass != .compact {
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            // A smaller face on iPhone: the name has about half the row.
            .font(horizontalSizeClass == .compact ? .footnote.weight(.medium) : .subheadline.weight(.medium))
            .padding(.horizontal, horizontalSizeClass == .compact ? 8 : 12)
            .padding(.vertical, 7)
            .background(LocalMLXTheme.subtleFill, in: Capsule())
            .localMLXTouchTarget()
        }
        .menuOrder(.fixed)
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .disabled(isDisabled)
        .accessibilityLabel(title)
        .accessibilityValue(isModelLoaded && !isAppleModelSelected ? Text("Loaded") : Text(verbatim: ""))
        .accessibilityHint("Choose a model for this conversation.")
    }

    private var isAppleModelSelected: Bool {
        selectedModel?.isAppleSystemModel == true
    }

    /// Built-in model: listed even when unavailable, with the reason.
    private var appleModelButton: some View {
        let reason = AppleModelAvailability.current.reason
        return Button {
            onSelectModel(.appleIntelligence)
        } label: {
            Image(systemName: isAppleModelSelected ? "checkmark" : "apple.logo")
            Text(LocalModel.appleIntelligence.name)
            if let reason {
                Text(reason)
            } else {
                Text("Built in, nothing to download")
            }
        }
        .disabled(reason != nil)
    }

    private var title: Text {
        if let name = selectedModel?.name ?? conversationModelName {
            Text(ContentPolicy.shortModelName(name, dropsChatSuffix: horizontalSizeClass == .compact))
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
