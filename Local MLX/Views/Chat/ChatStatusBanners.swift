import SwiftUI

/// Inline notice shown when the selected model fails to load.
struct ChatModelLoadErrorBanner: View {
    let message: String
    let onRetry: (() -> Void)?
    let onOpenModels: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        LocalMLXInlineNotice(
            tone: .warning,
            title: "Couldn't Load Model",
            message: message,
            actionTitle: onRetry != nil ? "Retry" : nil,
            onAction: onRetry,
            secondaryActionTitle: "Models",
            onSecondaryAction: onOpenModels,
            onDismiss: onDismiss
        )
        .frame(maxWidth: ChatStyle.columnWidth)
    }
}

/// Inline notice shown when the conversation was created with a model that is no longer installed.
struct ChatMissingModelBanner: View {
    let originalName: String
    let selectedModel: LocalModel?
    let models: [LocalModel]
    let onSelectModel: (LocalModel) -> Void
    let onFindModel: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 10) {
                message
                Spacer(minLength: 8)
                actions
            }
            VStack(alignment: .leading, spacing: 8) {
                message
                actions
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.card)
        .frame(maxWidth: ChatStyle.columnWidth)
    }

    private var message: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: selectedModel == nil ? "cpu" : "arrow.triangle.swap")
                .foregroundStyle(selectedModel == nil ? LocalMLXTheme.warningTint : LocalMLXTheme.accent)
            Group {
                if let selectedModel {
                    Text("Original model \"\(originalName)\" is not installed. Continuing with \(selectedModel.name).")
                } else {
                    Text("Original model \"\(originalName)\" is not installed on this device. History remains readable.")
                }
            }
            .font(LocalMLXTheme.Typography.metadata)
            .foregroundStyle(LocalMLXTheme.Ink.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var actions: some View {
        if selectedModel == nil {
            HStack(spacing: 8) {
                if !models.isEmpty {
                    Menu("Select Model") {
                        ForEach(models) { candidate in
                            Button(candidate.name) {
                                onSelectModel(candidate)
                            }
                        }
                    }
                    .controlSize(.small)
                }
                Button("Find in Model Center", action: onFindModel)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
    }
}

/// Inline notice for a chat-level error, dismissible by the user.
struct ChatErrorBanner: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        LocalMLXInlineNotice(
            tone: .warning,
            message: message,
            onDismiss: onDismiss
        )
        .frame(maxWidth: ChatStyle.columnWidth)
    }
}

/// Current step of a model load, with Cancel while stopping is still possible.
struct ChatModelLoadingBanner: View {
    let progress: LocalChatViewModel.ModelLoadProgress
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: LocalMLXTheme.Spacing.sm) {
            header
            steps
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.card)
        .frame(maxWidth: ChatStyle.columnWidth)
    }

    /// The four steps of a load. No percentage: none is measured.
    private var steps: some View {
        HStack(spacing: LocalMLXTheme.Spacing.xs) {
            ForEach(0..<4, id: \.self) { index in
                Capsule()
                    .fill(index <= stepIndex ? LocalMLXTheme.accent : LocalMLXTheme.GaugeColor.track)
                    .frame(height: 4)
            }
        }
        .accessibilityHidden(true)
    }

    private var stepIndex: Int {
        switch progress.phase {
        case .preparing: 0
        case .readingModel: 1
        case .warmingUp: 2
        case .restoringConversation: 3
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Loading Model")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(LocalMLXTheme.Ink.primary)
                Text(progress.modelName)
                    .font(.caption)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                step
                    .font(.caption)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            if progress.isCancellable {
                Button("Cancel", role: .cancel, action: onCancel)
                    .buttonStyle(.bordered)
                    .keyboardShortcut(.cancelAction)
                    .disabled(progress.isCancelling)
            }
        }
    }

    private var step: Text {
        if progress.isCancelling {
            return Text("Cancelling after the current step…")
        }
        return switch progress.phase {
        case .preparing: Text("Preparing…")
        case .readingModel: Text("Reading model files…")
        case .warmingUp: Text("Optimizing for this device…")
        case .restoringConversation: Text("Restoring conversation…")
        }
    }
}

#Preview("Model Loading") {
    VStack {
        ChatModelLoadingBanner(
            progress: .init(modelName: "mlx-community/Qwen3-8B-4bit", phase: .readingModel, isCancellable: true),
            onCancel: {}
        )
        ChatModelLoadingBanner(
            progress: .init(modelName: "mlx-community/Qwen3-8B-4bit", isCancellable: true, isCancelling: true),
            onCancel: {}
        )
    }
    .padding()
    .frame(width: 520)
}
