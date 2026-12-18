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
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.medium)
        .frame(maxWidth: ChatStyle.columnWidth)
    }

    private var message: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: selectedModel == nil ? "cpu" : "arrow.triangle.swap")
                .foregroundStyle(selectedModel == nil ? .orange : LocalMLXTheme.accent)
            Group {
                if let selectedModel {
                    Text("Original model \"\(originalName)\" is not installed. Continuing with \(selectedModel.name).")
                } else {
                    Text("Original model \"\(originalName)\" is not installed on this device. History remains readable.")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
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
