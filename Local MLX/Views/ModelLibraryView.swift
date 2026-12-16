import SwiftUI
import UniformTypeIdentifiers

struct ModelLibraryView: View {
    let library: LocalModelLibrary
    let loadedModelID: UUID?
    let isModelBusy: Bool
    let onUnloadSelectedModel: @MainActor @Sendable () async -> Bool
    let onOpenDiscover: (() -> Void)?

    @State private var isImporterPresented = false
    @State private var isModelCenterPresented = false
    @State private var isSetupGuidePresented = false
    @State private var shouldOpenCatalogAfterGuide = false
    @State private var pendingSearchQuery: String?
    @State private var pendingModelKind: LocalModelKind = .text
    @State private var isErrorAlertPresented = false
    @State private var modelPendingUninstall: LocalModel?

    init(
        library: LocalModelLibrary,
        loadedModelID: UUID? = nil,
        isModelBusy: Bool = false,
        onUnloadSelectedModel: @escaping @MainActor @Sendable () async -> Bool = { true },
        onOpenDiscover: (() -> Void)? = nil
    ) {
        self.library = library
        self.loadedModelID = loadedModelID
        self.isModelBusy = isModelBusy
        self.onUnloadSelectedModel = onUnloadSelectedModel
        self.onOpenDiscover = onOpenDiscover
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !library.models.isEmpty {
                pageSummaryBar
                    .padding(.bottom, 16)
            }

            if library.isLoading {
                ProgressView("Loading Models")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if library.models.isEmpty {
                emptyModelsState
            } else {
                modelList
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .frame(maxWidth: 1_080, maxHeight: .infinity, alignment: .topLeading)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LocalMLXTheme.canvasBackground)
        .navigationTitle("Models")
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    if let onOpenDiscover {
                        onOpenDiscover()
                    } else {
                        isModelCenterPresented = true
                    }
                } label: {
                    Label("Discover", systemImage: "globe")
                }
                .help("Browse and filter Hugging Face MLX models")
            }

            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Help Me Choose", systemImage: "sparkles.rectangle.stack") {
                        isSetupGuidePresented = true
                    }
                    Button("Import Model", systemImage: "square.and.arrow.down") {
                        isImporterPresented = true
                    }
                } label: {
                    Label("Add Model", systemImage: "plus")
                }
                .disabled(library.isLoading || library.isImporting || library.isUninstallingModel)
            }
        }
        .overlay {
            if library.isImporting || library.isUninstallingModel {
                ProgressView(library.isImporting ? "Importing Model" : "Uninstalling Model")
                    .padding(22)
                    .localMLXSurface(cornerRadius: LocalMLXTheme.cardCornerRadius)
            }
        }
        .sheet(isPresented: $isModelCenterPresented, onDismiss: {
            pendingSearchQuery = nil
            pendingModelKind = .text
        }) {
            ModelCenterView(
                library: library,
                initialSearchText: pendingSearchQuery ?? "",
                initialKind: pendingModelKind
            )
        }
        .sheet(isPresented: $isSetupGuidePresented, onDismiss: {
            guard shouldOpenCatalogAfterGuide else { return }
            shouldOpenCatalogAfterGuide = false
            isModelCenterPresented = true
        }) {
            ModelSetupWizardView { kind, query in
                pendingModelKind = kind
                pendingSearchQuery = query
                shouldOpenCatalogAfterGuide = true
                isSetupGuidePresented = false
            }
        }
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                library.importModel(from: url)
            case .failure(let error):
                if (error as? CocoaError)?.code != .userCancelled {
                    library.report(error)
                }
            }
        }
        .onChange(of: library.errorMessage, initial: true) { _, message in
            isErrorAlertPresented = message != nil
        }
        .alert("Model Library Error", isPresented: $isErrorAlertPresented) {
            Button("OK", role: .cancel) {
                library.clearError()
            }
        } message: {
            if let errorMessage = library.errorMessage {
                Text(errorMessage)
            } else {
                Text("An unexpected error occurred.")
            }
        }
        .confirmationDialog(
            "Uninstall Model?",
            isPresented: Binding(
                get: { modelPendingUninstall != nil },
                set: { if !$0 { modelPendingUninstall = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Uninstall", role: .destructive) {
                guard let model = modelPendingUninstall else { return }
                modelPendingUninstall = nil
                uninstall(model)
            }
            Button("Cancel", role: .cancel) {
                modelPendingUninstall = nil
            }
        } message: {
            if let modelPendingUninstall {
                Text("Delete the Local MLX installed copy of \(modelPendingUninstall.name)? The shared Hugging Face download cache is kept and may continue to use disk space.")
            }
        }
    }

    private var pageSummaryBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Choose a model stored on this device for your conversations.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 14) {
                if library.models.count == 1 {
                    Label("1 local model", systemImage: "cpu")
                } else {
                    Label("\(library.models.count) local models", systemImage: "cpu")
                }
                if let selectedModel = library.selectedModel {
                    Label("Active: \(selectedModel.name)", systemImage: "checkmark.circle")
                        .lineLimit(1)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var modelList: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(library.models) { model in
                    LocalModelRow(
                        model: model,
                        library: library,
                        isSelected: model.id == library.selectedModelID,
                        isLoaded: model.id == loadedModelID,
                        isModelBusy: isModelBusy,
                        isOperationInProgress: library.isImporting || library.isUninstallingModel,
                        onSelect: { library.selectModel(model) },
                        onUninstall: { modelPendingUninstall = model }
                    )
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    private func uninstall(_ model: LocalModel) {
        Task { @MainActor in
            guard !isModelBusy else {
                library.report(ModelLibraryError.operationInProgress)
                return
            }
            if loadedModelID == model.id, !(await onUnloadSelectedModel()) {
                library.report(ModelLibraryError.operationInProgress)
                return
            }
            do {
                try await library.uninstallModel(model)
            } catch {
                library.report(error)
            }
        }
    }

    private var setupGuideButton: some View {
        Button {
            isSetupGuidePresented = true
        } label: {
            Label("Help Me Choose", systemImage: "sparkles.rectangle.stack")
        }
        .buttonStyle(.bordered)
        .disabled(library.isLoading || library.isImporting || library.isUninstallingModel)
    }

    private var emptyModelsState: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: library.errorMessage == nil ? "cpu.fill" : "exclamationmark.triangle")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(library.errorMessage == nil ? LocalMLXTheme.accent : Color.orange)
                    .frame(width: 56, height: 56)
                    .background(
                        library.errorMessage == nil ? LocalMLXTheme.accentWash : Color.orange.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: LocalMLXTheme.mediumCornerRadius, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: LocalMLXTheme.mediumCornerRadius, style: .continuous)
                            .strokeBorder(
                                library.errorMessage == nil ? LocalMLXTheme.accentOutline : Color.orange.opacity(0.25),
                                lineWidth: 1
                            )
                    }
                    .accessibilityHidden(true)

                VStack(spacing: 8) {
                    Text(library.errorMessage == nil ? "No Models Installed" : "Model Library Needs Attention")
                        .font(.title2.weight(.bold))
                        .multilineTextAlignment(.center)

                    if let errorMessage = library.errorMessage {
                        Text(errorMessage)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("Choose a compatible model to begin. Import one from this device or browse the catalog.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        browseButton
                        setupGuideButton
                        importButton
                    }

                    VStack(spacing: 10) {
                        browseButton
                        HStack(spacing: 10) {
                            setupGuideButton
                            importButton
                        }
                    }
                }

                Divider()

                Text("Model discovery and downloads use the internet. Generation runs on this device after the model is installed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(28)
            .frame(maxWidth: 560)
            .localMLXSurface(cornerRadius: LocalMLXTheme.cardCornerRadius)
            .padding(24)
            .frame(maxWidth: .infinity, minHeight: 420, alignment: .center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var importButton: some View {
        Button {
            isImporterPresented = true
        } label: {
            Label("Import Model", systemImage: "square.and.arrow.down")
        }
        .buttonStyle(.bordered)
        .disabled(library.isLoading || library.isImporting || library.isUninstallingModel)
    }

    private var browseButton: some View {
        Button {
            if let onOpenDiscover {
                onOpenDiscover()
            } else {
                isModelCenterPresented = true
            }
        } label: {
            Label("Browse Catalog", systemImage: "globe")
        }
        .buttonStyle(.borderedProminent)
        .tint(LocalMLXTheme.accent)
        .controlSize(.large)
        .disabled(library.isLoading || library.isImporting || library.isUninstallingModel)
    }
}

private struct LocalModelRow: View {
    let model: LocalModel
    let library: LocalModelLibrary
    let isSelected: Bool
    let isLoaded: Bool
    let isModelBusy: Bool
    let isOperationInProgress: Bool
    let onSelect: () -> Void
    let onUninstall: () -> Void

    @State private var storageDetails: LocalModelStorageDetails?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 14) {
                modelIcon
                modelDetails
                Spacer(minLength: 10)
                selectionButton
                optionsMenu
            }

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    modelIcon
                    modelDetails
                    Spacer(minLength: 0)
                    optionsMenu
                }
                HStack {
                    Spacer()
                    selectionButton
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.outline
                .frame(height: 1)
        }
        .task(id: model.id) {
            storageDetails = await library.storageDetails(for: model)
        }
    }

    private var modelIcon: some View {
        Image(systemName: isSelected ? "checkmark" : model.kind == .vision ? "eye.fill" : "cpu.fill")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(LocalMLXTheme.accent)
            .frame(width: 42, height: 42)
            .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var modelDetails: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(model.name)
                .font(.headline)
                .lineLimit(2)
                .truncationMode(.middle)

            HStack(spacing: 7) {
                LocalMLXStatusPill(
                    title: model.kind == .vision ? "Vision Model" : "Text Model",
                    symbol: model.kind == .vision ? "eye" : "text.alignleft"
                )
                Text("Imported \(model.importedAt, format: .dateTime.month(.abbreviated).day().year())")
                    .lineLimit(1)
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            ViewThatFits(in: .horizontal) {
                storageFacts
                VStack(alignment: .leading, spacing: 4) {
                    storageFacts
                }
            }
        }
    }

    @ViewBuilder
    private var storageFacts: some View {
        HStack(spacing: 12) {
            if let byteCount = storageDetails?.byteCount, byteCount > 0 {
                Label("Local copy: \(byteCount.formatted(.byteCount(style: .file)))", systemImage: "internaldrive")
                    .help("Size of the installed Local MLX copy. The shared Hugging Face cache is not included.")
            }
            if let quantizationBits = storageDetails?.quantizationBits {
                Label("\(quantizationBits)-bit weights", systemImage: "square.stack.3d.up")
            }
            if let maximumContextTokens = storageDetails?.maximumContextTokens {
                Label("Configured context: \(maximumContextTokens.formatted()) tokens", systemImage: "text.alignleft")
            }
            if let architecture = storageDetails?.architecture {
                Text(architecture)
                    .textSelection(.enabled)
                    .help("Architecture reported by config.json")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private var selectionButton: some View {
        Group {
            if isSelected {
                LocalMLXStatusPill(
                    title: isLoaded ? "Loaded in Chat" : "Selected",
                    symbol: "checkmark.circle.fill"
                )
            } else {
                Button(action: onSelect) {
                    Label("Use for Chat", systemImage: "bubble.left")
                }
                .buttonStyle(.bordered)
                .disabled(isModelBusy || isOperationInProgress)
            }
        }
        .accessibilityHint(isSelected ? Text("This model is selected for chat.") : Text("Select this model for chat."))
    }

    private var optionsMenu: some View {
        Menu {
            if !isSelected {
                Button("Use for Chat", systemImage: "bubble.left", action: onSelect)
                    .disabled(isModelBusy || isOperationInProgress)
            }
            Button(role: .destructive, action: onUninstall) {
                Label("Uninstall Model", systemImage: "trash")
            }
            .disabled(isModelBusy || isOperationInProgress)
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.medium))
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .accessibilityLabel("Model options for \(model.name)")
        .help("Model options")
    }
}
