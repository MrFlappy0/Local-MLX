import SwiftUI

/// The running download: repository, progress and cancellation.
struct ModelDownloadDetailView: View {
    @Environment(\.locale) private var locale

    let modelID: String
    let modelCenter: ModelCenterViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: modelID)
                .font(.caption.monospaced())
            ModelDownloadProgressSection(
                progress: modelCenter.downloadProgress,
                isFinalizingDownload: modelCenter.isFinalizingDownload,
                locale: locale
            )
            if !modelCenter.isFinalizingDownload {
                Button("Cancel") { modelCenter.cancelDownload() }
            }
        }
    }
}

/// Discreet toolbar indicator that follows a download from outside the catalog,
/// then offers the finished model. Empty when there is nothing to report.
struct ModelDownloadToolbarButton: View {
    let modelCenter: ModelCenterViewModel
    let library: LocalModelLibrary
    /// Switching models has to wait for the current response.
    let isModelBusy: Bool

    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            Label {
                Text(title)
            } icon: {
                icon
            }
        }
        .help(Text(title))
        .accessibilityValue(modelCenter.downloadProgress?.formattedPercentage(locale: AppLanguage.locale) ?? "")
        .popover(isPresented: $isPresented) {
            popoverContent
                .padding(16)
                .frame(width: 300)
                .presentationCompactAdaptation(.popover)
        }
    }

    /// Whether the toolbar should show the item at all.
    static func isNeeded(modelCenter: ModelCenterViewModel, library: LocalModelLibrary) -> Bool {
        modelCenter.downloadingModelID != nil
            || modelCenter.downloadError != nil
            || offeredModel(modelCenter: modelCenter, library: library) != nil
    }

    private static func offeredModel(modelCenter: ModelCenterViewModel, library: LocalModelLibrary) -> LocalModel? {
        guard let model = modelCenter.completedModel(in: library),
              model.id != library.selectedModelID
        else { return nil }
        return model
    }

    private var title: LocalizedStringKey {
        if modelCenter.downloadingModelID != nil { return "Model Download" }
        if modelCenter.downloadError != nil { return "Model Download Failed" }
        return "Download Complete"
    }

    @ViewBuilder
    private var icon: some View {
        if modelCenter.downloadingModelID != nil {
            if let fraction = modelCenter.downloadProgress?.displayFraction {
                ZStack {
                    Circle()
                        .stroke(.quaternary, lineWidth: 2)
                    Circle()
                        .trim(from: 0, to: fraction)
                        .stroke(LocalMLXTheme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Image(systemName: "arrow.down")
                        .font(.system(size: 8, weight: .bold))
                }
                .frame(width: 18, height: 18)
            } else {
                Image(systemName: "arrow.down.circle")
            }
        } else if modelCenter.downloadError != nil {
            Image(systemName: "exclamationmark.triangle")
        } else {
            Image(systemName: "checkmark.circle")
        }
    }

    @ViewBuilder
    private var popoverContent: some View {
        if let downloadingID = modelCenter.downloadingModelID {
            ModelDownloadDetailView(modelID: downloadingID, modelCenter: modelCenter)
        } else if let error = modelCenter.downloadError {
            VStack(alignment: .leading, spacing: 10) {
                Text("Model Download Failed")
                    .font(.headline)
                Text(verbatim: error)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Dismiss") {
                    isPresented = false
                    modelCenter.dismissDownloadError()
                }
            }
        } else if let model = Self.offeredModel(modelCenter: modelCenter, library: library) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Download Complete")
                    .font(.headline)
                Text(verbatim: model.name)
                    .font(.caption.monospaced())
                HStack {
                    Button("Use in Chat") {
                        isPresented = false
                        _ = modelCenter.useCompletedDownload(in: library)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(LocalMLXTheme.accent)
                    .disabled(isModelBusy)
                    Button("Dismiss") {
                        isPresented = false
                        modelCenter.dismissCompletedDownload()
                    }
                }
            }
        }
    }
}

extension View {
    /// Asks before a download that may not fit or may cost data. Attach it to each
    /// presentation layer that can start one; `isActive` picks the frontmost.
    func modelDownloadConfirmation(
        _ modelCenter: ModelCenterViewModel,
        library: LocalModelLibrary,
        isActive: Bool = true
    ) -> some View {
        modifier(ModelDownloadConfirmationModifier(
            modelCenter: modelCenter,
            library: library,
            isActive: isActive
        ))
    }
}

private struct ModelDownloadConfirmationModifier: ViewModifier {
    let modelCenter: ModelCenterViewModel
    let library: LocalModelLibrary
    let isActive: Bool

    private var isPresented: Binding<Bool> {
        Binding(
            get: { isActive && modelCenter.pendingConfirmation != nil },
            set: { if !$0 { modelCenter.cancelPendingDownload() } }
        )
    }

    func body(content: Content) -> some View {
        content.confirmationDialog(
            "Download This Model?",
            isPresented: isPresented,
            titleVisibility: .visible,
            presenting: modelCenter.pendingConfirmation,
            actions: { (confirmation: ModelDownloadConfirmation) in
                Button("Download Anyway") {
                    modelCenter.download(confirmation.model, into: library)
                }
                Button("Cancel", role: .cancel) {}
            },
            message: { (confirmation: ModelDownloadConfirmation) in
                Text(verbatim: Self.message(for: confirmation))
            }
        )
    }

    private static func message(for confirmation: ModelDownloadConfirmation) -> String {
        confirmation.warnings.map { $0.message }.joined(separator: "\n\n")
    }
}
