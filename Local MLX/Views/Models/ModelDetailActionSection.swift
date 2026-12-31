import SwiftUI

/// The single action of a model's detail, with whatever explains its current state right under it.
struct ModelDetailActionSection: View {
    @Environment(\.locale) private var locale

    let model: ModelCatalogEntry
    let installedModel: LocalModel?
    let isDownloading: Bool
    let isAnyDownloadInProgress: Bool
    let isFinalizingDownload: Bool
    let progress: ModelCenterDownloadProgress?
    let hasDownloadFailed: Bool
    let onDownload: () -> Void
    let onCancel: () -> Void
    let onRetry: (() -> Void)?
    let onUseInstalled: (LocalModel) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            actionButton
                .controlSize(.large)

            if isDownloading {
                ModelDownloadProgressSection(
                    progress: progress,
                    isFinalizingDownload: isFinalizingDownload,
                    locale: locale
                )
            }

            if hasDownloadFailed && !isDownloading {
                LocalMLXInlineNotice(
                    tone: .error,
                    title: "Download Failed",
                    message: localizedString("The previous download attempt did not complete. Cached files remain reusable when you retry.", locale: locale)
                )
            }

            if !model.hasChatTemplate {
                LocalMLXInlineNotice(
                    tone: .warning,
                    message: localizedString("This repository has no chat template: it is a base model and answers poorly in a conversation.", locale: locale)
                )
            }
        }
    }

    private var action: ModelPrimaryAction {
        .resolve(
            isInstalled: installedModel != nil,
            isDownloading: isDownloading,
            isFinalizing: isFinalizingDownload,
            canRetry: hasDownloadFailed && onRetry != nil,
            cachedPartialBytes: model.cachedPartialBytes
        )
    }

    @ViewBuilder
    private var actionButton: some View {
        switch action {
        case .use:
            Button {
                if let installedModel { onUseInstalled(installedModel) }
            } label: {
                actionLabel("Use in Chat", symbol: "bubble.left.and.bubble.right")
            }
            .localMLXProminentButton()
        case .installing:
            LocalMLXStatusPill(title: "Installing Model", symbol: "arrow.down.circle")
        case .cancel:
            Button(action: onCancel) {
                actionLabel("Cancel", symbol: "xmark")
            }
            .buttonStyle(.bordered)
        case .retry:
            Button {
                onRetry?()
            } label: {
                actionLabel("Retry Download", symbol: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent)
            .tint(LocalMLXTheme.warningFill)
            .disabled(isAnyDownloadInProgress)
        case .download:
            Button(action: onDownload) {
                actionLabel(downloadTitle, symbol: "arrow.down.circle")
            }
            .localMLXProminentButton()
            .disabled(isAnyDownloadInProgress)
        case let .resume(bytes):
            Button(action: onDownload) {
                actionLabel("Resume (\(formattedBytes(bytes, style: .file)))", symbol: "arrow.clockwise.circle")
            }
            .localMLXProminentButton()
            .disabled(isAnyDownloadInProgress)
        }
    }

    /// The size is part of the decision, so it is part of the button.
    private var downloadTitle: LocalizedStringKey {
        guard let size = model.estimatedSizeBytes, size > 0 else { return "Download" }
        return "Download \(formattedBytes(size, style: .file))"
    }

    private func actionLabel(_ title: LocalizedStringKey, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            // Under the thumb on a phone or a tablet; its own width with a pointer.
            .frame(maxWidth: Self.buttonWidth)
    }

    #if os(iOS)
    private static let buttonWidth: CGFloat? = .infinity
    #else
    private static let buttonWidth: CGFloat? = nil
    #endif
}
