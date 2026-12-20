import Foundation
import SwiftUI

struct ChatHeaderView: View {
    let selectedModel: LocalModel?
    let conversationModelName: String?
    let models: [LocalModel]
    let isDisabled: Bool
    let isModelLoaded: Bool
    let isLoadingModel: Bool
    let isGenerating: Bool
    let isThinking: Bool
    let isBenchmarking: Bool
    let isServingExternalRequest: Bool
    let isUnloadingModel: Bool
    let isResettingConversation: Bool
    let hasModelLoadError: Bool
    let liveTokensPerSecond: Double?
    let loadedModelMemoryBytes: Int?
    let isThinkingEnabled: Bool
    let onToggleThinking: () -> Void
    let onSelectModel: (LocalModel) -> Void
    let onLoadModel: () -> Void
    let onUnloadModel: () -> Void
    let onOpenModels: () -> Void
    let onOpenDiscover: (() -> Void)?

    init(
        selectedModel: LocalModel?,
        conversationModelName: String? = nil,
        models: [LocalModel],
        isDisabled: Bool,
        isModelLoaded: Bool,
        isLoadingModel: Bool,
        isGenerating: Bool,
        isThinking: Bool,
        isBenchmarking: Bool,
        isServingExternalRequest: Bool,
        isUnloadingModel: Bool,
        isResettingConversation: Bool,
        hasModelLoadError: Bool = false,
        liveTokensPerSecond: Double?,
        loadedModelMemoryBytes: Int?,
        isThinkingEnabled: Bool,
        onToggleThinking: @escaping () -> Void,
        onSelectModel: @escaping (LocalModel) -> Void,
        onLoadModel: @escaping () -> Void,
        onUnloadModel: @escaping () -> Void,
        onOpenModels: @escaping () -> Void,
        onOpenDiscover: (() -> Void)? = nil
    ) {
        self.selectedModel = selectedModel
        self.conversationModelName = conversationModelName
        self.models = models
        self.isDisabled = isDisabled
        self.isModelLoaded = isModelLoaded
        self.isLoadingModel = isLoadingModel
        self.isGenerating = isGenerating
        self.isThinking = isThinking
        self.isBenchmarking = isBenchmarking
        self.isServingExternalRequest = isServingExternalRequest
        self.isUnloadingModel = isUnloadingModel
        self.isResettingConversation = isResettingConversation
        self.hasModelLoadError = hasModelLoadError
        self.liveTokensPerSecond = liveTokensPerSecond
        self.loadedModelMemoryBytes = loadedModelMemoryBytes
        self.isThinkingEnabled = isThinkingEnabled
        self.onToggleThinking = onToggleThinking
        self.onSelectModel = onSelectModel
        self.onLoadModel = onLoadModel
        self.onUnloadModel = onUnloadModel
        self.onOpenModels = onOpenModels
        self.onOpenDiscover = onOpenDiscover
    }

    @Environment(\.locale) private var locale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    private var actionButtonSize: CGFloat {
        #if os(iOS)
        return 34
        #else
        return 28
        #endif
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                modelSelectorMenu
                Spacer(minLength: 4)
                thinkingToggleButton(compact: isCompactWidth)
                speedBadge
                if !isCompactWidth {
                    memoryBadge
                    statusIndicator
                }
                loadUnloadButton
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    modelSelectorMenu
                    Spacer(minLength: 4)
                    loadUnloadButton
                }
                HStack(spacing: 8) {
                    thinkingToggleButton(compact: true)
                    speedBadge
                    statusIndicator
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.hairline.frame(height: 1)
        }
    }

    private var modelSelectorMenu: some View {
        Menu {
            if !models.isEmpty {
                ForEach(models) { model in
                    Button {
                        onSelectModel(model)
                    } label: {
                        if model.id == selectedModel?.id {
                            Label(model.name, systemImage: "checkmark")
                        } else {
                            Label(
                                model.name,
                                systemImage: model.kind == .vision ? "eye" : "cpu"
                            )
                        }
                    }
                }
                Divider()
            }

            Button(action: onOpenModels) {
                Label("Manage Models", systemImage: "square.stack.3d.up")
            }

            if let onOpenDiscover {
                Button(action: onOpenDiscover) {
                    Label("Browse Hugging Face", systemImage: "globe")
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: selectedModel?.kind == .vision ? "eye.circle.fill" : "cpu.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(LocalMLXTheme.accent)

                if let selectedModel {
                    Text(selectedModel.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else if let conversationModelName {
                    Text(conversationModelName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text("Select a Model")
                        .font(.subheadline.weight(.semibold))
                }

                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(LocalMLXTheme.cardBackground, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous)
                    .strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
            }
        }
        .menuStyle(.borderlessButton)
        .disabled(isDisabled)
        .accessibilityHint("Choose a model for this conversation.")
    }

    private func thinkingToggleButton(compact: Bool) -> some View {
        Button(action: onToggleThinking) {
            Group {
                if compact {
                    Image(systemName: isThinkingEnabled ? "sparkles" : "bolt")
                } else {
                    Label(
                        isThinkingEnabled ? "Thinking On" : "Fast Mode",
                        systemImage: isThinkingEnabled ? "sparkles" : "bolt"
                    )
                }
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(isThinkingEnabled ? LocalMLXTheme.accent : .secondary)
            .padding(.horizontal, compact ? 9 : 10)
            .padding(.vertical, 5)
            .background(
                isThinkingEnabled ? LocalMLXTheme.accentWash : LocalMLXTheme.cardBackground,
                in: Capsule()
            )
            .overlay {
                Capsule().strokeBorder(
                    isThinkingEnabled ? LocalMLXTheme.accentOutline : LocalMLXTheme.outline,
                    lineWidth: 1
                )
            }
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .accessibilityLabel(isThinkingEnabled ? "Thinking On" : "Fast Mode")
        .accessibilityHint("Toggle reasoning trace.")
        .help("Toggle reasoning trace (or use /offthink and /onthink)")
    }

    @ViewBuilder
    private var speedBadge: some View {
        if let liveTokensPerSecond, (isGenerating || liveTokensPerSecond > 0) {
            let formatted = liveTokensPerSecond.formatted(
                .number.precision(.fractionLength(1)).locale(locale)
            )
            LocalMLXMetricBadge(
                text: isCompactWidth ? formatted : "\(formatted) tok/s",
                symbol: "bolt.fill",
                tint: isGenerating ? LocalMLXTheme.accent : .secondary
            )
        }
    }

    @ViewBuilder
    private var memoryBadge: some View {
        if let loadedModelMemoryBytes, loadedModelMemoryBytes > 0, isModelLoaded {
            LocalMLXMetricBadge(
                text: ByteCountFormatter.string(fromByteCount: Int64(loadedModelMemoryBytes), countStyle: .memory),
                symbol: "memorychip"
            )
            .help("Resident MLX tensor memory")
        }
    }

    @ViewBuilder
    private var loadUnloadButton: some View {
        if isModelLoaded {
            Button(action: onUnloadModel) {
                Image(systemName: "eject")
                    .font(.caption.weight(.semibold))
                    .frame(width: actionButtonSize, height: actionButtonSize)
                    .background(LocalMLXTheme.cardBackground, in: Circle())
                    .overlay {
                        Circle().strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .disabled(isDisabled || isUnloadingModel)
            .help("Unload the selected model to release memory.")
            .accessibilityLabel("Unload Model")
        } else if selectedModel != nil, !isLoadingModel, !isResettingConversation, !isUnloadingModel {
            Button(action: onLoadModel) {
                Image(systemName: "arrow.down.circle")
                    .font(.caption.weight(.semibold))
                    .frame(width: actionButtonSize, height: actionButtonSize)
                    .background(LocalMLXTheme.cardBackground, in: Circle())
                    .overlay {
                        Circle().strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .disabled(isDisabled)
            .help("Load the selected model into memory.")
            .accessibilityLabel("Load Model")
        }
    }

    private var modelState: LocalModelState {
        LocalModelState.resolve(
            selectedName: selectedModel?.name ?? "",
            isLoaded: isModelLoaded,
            isLoading: isLoadingModel,
            hasLoadError: hasModelLoadError
        )
    }

    @ViewBuilder
    private var statusIndicator: some View {
        if isLoadingModel {
            LocalMLXModelStateBadge(state: modelState)
        } else if isBenchmarking {
            LocalMLXStatusPill(title: "Benchmarking…", symbol: "speedometer", tint: LocalMLXTheme.accent)
        } else if isUnloadingModel {
            LocalMLXStatusPill(title: "Unloading Model", symbol: "eject", tint: .secondary)
        } else if isResettingConversation {
            LocalMLXStatusPill(title: "Starting a New Conversation", symbol: "arrow.clockwise", tint: .secondary)
        } else if isServingExternalRequest {
            LocalMLXStatusPill(title: "Serving Local API", symbol: "network")
        } else if isGenerating {
            LocalMLXStatusPill(
                title: isThinking ? "Thinking" : "Generating",
                symbol: isThinking ? "sparkles" : "waveform",
                tint: LocalMLXTheme.accent
            )
        } else if isModelLoaded {
            LocalMLXModelStateBadge(state: modelState)
        } else if hasModelLoadError {
            LocalMLXModelStateBadge(state: modelState)
        } else if selectedModel != nil {
            LocalMLXStatusPill(title: "Model Unloaded", symbol: "memorychip", tint: .secondary)
        } else if conversationModelName != nil {
            LocalMLXStatusPill(title: "Model Not Installed", symbol: "exclamationmark.circle", tint: LocalMLXTheme.warningTint)
        }
    }
}
