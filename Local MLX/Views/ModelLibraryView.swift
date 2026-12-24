import SwiftUI
import UniformTypeIdentifiers

struct ModelLibraryView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let library: LocalModelLibrary
    /// The app's catalog model; without it the sheet creates its own.
    let modelCenter: ModelCenterViewModel?
    let loadedModelID: UUID?
    let isModelBusy: Bool
    let onUnloadSelectedModel: @MainActor @Sendable () async -> Bool
    let onOpenDiscover: (() -> Void)?
    /// Fixed facts for previews, so rows never read model storage.
    private let previewStorageDetails: [UUID: LocalModelStorageDetails]?

    @State private var searchText = ""
    @State private var kindFilter: LibraryKindFilter = .all
    @State private var isImporterPresented = false
    @State private var isModelCenterPresented = false
    @State private var isSetupGuidePresented = false
    @State private var shouldOpenCatalogAfterGuide = false
    @State private var pendingSearchQuery: String?
    @State private var pendingModelKind: LocalModelKind = .text
    @State private var modelPendingUninstall: LocalModel?

    init(
        library: LocalModelLibrary,
        modelCenter: ModelCenterViewModel? = nil,
        loadedModelID: UUID? = nil,
        isModelBusy: Bool = false,
        onUnloadSelectedModel: @escaping @MainActor @Sendable () async -> Bool = { true },
        onOpenDiscover: (() -> Void)? = nil,
        previewStorageDetails: [UUID: LocalModelStorageDetails]? = nil
    ) {
        self.library = library
        self.modelCenter = modelCenter
        self.loadedModelID = loadedModelID
        self.isModelBusy = isModelBusy
        self.onUnloadSelectedModel = onUnloadSelectedModel
        self.onOpenDiscover = onOpenDiscover
        self.previewStorageDetails = previewStorageDetails
    }

    private var filteredModels: [LocalModel] {
        let needle = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return library.models.filter { model in
            guard kindFilter.matches(model) else { return false }
            guard !needle.isEmpty else { return true }
            return model.name.localizedCaseInsensitiveContains(needle)
        }
    }

    private var isLibraryBusy: Bool {
        library.isLoading || library.isImporting || library.isUninstallingModel
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
                if !library.models.isEmpty {
                    LocalMLXPageHeader(
                        "Models",
                        subtitle: "Manage local MLX models on this device, inspect storage details, or add a new model.",
                        statusTitle: library.models.count == 1
                            ? LocalizedStringKey("1 local model")
                            : LocalizedStringKey("\(library.models.count) local models"),
                        statusSymbol: "cpu"
                    ) {
                        LocalMLXFlowLayout(spacing: 8, lineSpacing: 6) {
                            Button {
                                openCatalog()
                            } label: {
                                Label("Discover Models", systemImage: "globe")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(LocalMLXTheme.accent)
                            .controlSize(.small)
                            .disabled(isLibraryBusy)

                            Button {
                                isSetupGuidePresented = true
                            } label: {
                                Label("Help Me Choose", systemImage: "wand.and.stars")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(isLibraryBusy)

                            Button {
                                isImporterPresented = true
                            } label: {
                                Label("Import Folder…", systemImage: "square.and.arrow.down")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(isLibraryBusy)
                        }
                    }

                    ModelLibraryFilterBar(searchText: $searchText, kindFilter: $kindFilter)
                }

                if let errorMessage = library.errorMessage, !library.models.isEmpty {
                    LocalMLXInlineNotice(
                        tone: .warning,
                        title: "Model Library Error",
                        message: errorMessage,
                        onDismiss: { library.clearError() }
                    )
                }

                if library.isLoading {
                    ProgressView("Loading Models")
                        .frame(maxWidth: .infinity, minHeight: 320)
                } else if library.models.isEmpty {
                    emptyModelsState
                } else if filteredModels.isEmpty {
                    LocalMLXEmptyState(
                        title: "No Matching Models",
                        message: "No installed models match your current filter."
                    ) {
                        Button("Reset Filters") {
                            searchText = ""
                            kindFilter = .all
                        }
                        .buttonStyle(.bordered)
                    }
                    .frame(minHeight: 320)
                } else {
                    modelList
                }
            }
            .padding(.horizontal, horizontalSizeClass == .compact ? LocalMLXTheme.Spacing.lg : LocalMLXTheme.Spacing.xl)
            .padding(.vertical, 20)
            .frame(maxWidth: LocalMLXTheme.wideContentWidth, alignment: .topLeading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LocalMLXTheme.canvasBackground)
        .localizedNavigationTitle("Models")
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button(action: openCatalog) {
                    Label("Discover", systemImage: "globe")
                }
                .help("Browse and filter Hugging Face MLX models")
            }

            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Help Me Choose", systemImage: "sparkles.rectangle.stack") {
                        isSetupGuidePresented = true
                    }
                    Button("Import Folder…", systemImage: "square.and.arrow.down") {
                        isImporterPresented = true
                    }
                } label: {
                    Label("Add Model", systemImage: "plus")
                }
                .disabled(isLibraryBusy)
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
                initialKind: pendingModelKind,
                viewModel: modelCenter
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

    private var modelList: some View {
        LazyVStack(spacing: 0) {
            ForEach(filteredModels) { model in
                ModelLibraryRow(
                    model: model,
                    loadStorageDetails: {
                        if let previewStorageDetails { return previewStorageDetails[model.id] }
                        return await library.storageDetails(for: model)
                    },
                    isSelected: model.id == library.selectedModelID,
                    isLoaded: model.id == loadedModelID,
                    isModelBusy: isModelBusy,
                    isOperationInProgress: library.isImporting || library.isUninstallingModel,
                    onSelect: { library.selectModel(model) },
                    onUnload: {
                        Task { @MainActor in
                            _ = await onUnloadSelectedModel()
                        }
                    },
                    onUninstall: { modelPendingUninstall = model }
                )
            }
        }
        .padding(.vertical, 2)
    }

    private func openCatalog() {
        if let onOpenDiscover {
            onOpenDiscover()
        } else {
            isModelCenterPresented = true
        }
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

    private var emptyModelsState: some View {
        VStack(spacing: LocalMLXTheme.Spacing.md) {
            if let errorMessage = library.errorMessage {
                LocalMLXInlineNotice(
                    tone: .warning,
                    message: errorMessage,
                    onDismiss: { library.clearError() }
                )
                .frame(maxWidth: 520)
            }

            LocalMLXEmptyState(
                title: library.errorMessage == nil ? "No Models Installed" : "Model Library Needs Attention",
                message: "Choose a compatible model to begin. Import a model folder from this device or browse Hugging Face."
            ) {
                browseButton
                setupGuideButton
                importButton
            }

            Text("Model discovery and downloads use the internet. Generation runs on this device after the model is installed.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 420, alignment: .center)
    }

    private var setupGuideButton: some View {
        Button {
            isSetupGuidePresented = true
        } label: {
            Label("Help Me Choose", systemImage: "wand.and.stars")
        }
        .buttonStyle(.bordered)
        .disabled(isLibraryBusy)
    }

    private var importButton: some View {
        Button {
            isImporterPresented = true
        } label: {
            Label("Import Folder…", systemImage: "square.and.arrow.down")
        }
        .buttonStyle(.bordered)
        .disabled(isLibraryBusy)
    }

    private var browseButton: some View {
        Button(action: openCatalog) {
            Label("Discover Models", systemImage: "globe")
        }
        .buttonStyle(.borderedProminent)
        .tint(LocalMLXTheme.accent)
        .disabled(isLibraryBusy)
    }
}

#Preview("Model Library") {
    let models = [
        LocalModel(id: UUID(), name: "mlx-community/Qwen3-8B-4bit", directoryName: "preview-qwen", importedAt: .now),
        LocalModel(id: UUID(), name: "mlx-community/gemma-3-4b-it-qat-4bit", directoryName: "preview-gemma", importedAt: .now, kind: .vision),
    ]
    let details = Dictionary(uniqueKeysWithValues: models.map {
        ($0.id, LocalModelStorageDetails(byteCount: 4_600_000_000, architecture: nil, maximumContextTokens: nil, quantizationBits: 4))
    })
    NavigationStack {
        ModelLibraryView(
            library: LocalModelLibrary(previewModels: models),
            loadedModelID: models[0].id,
            previewStorageDetails: details
        )
    }
    .environment(\.loadsPublisherAvatars, false)
    #if os(macOS)
    .frame(width: 860, height: 560)
    #endif
}

#Preview("Empty Model Library") {
    NavigationStack {
        ModelLibraryView(library: LocalModelLibrary(previewModels: []))
    }
    .environment(\.loadsPublisherAvatars, false)
    #if os(macOS)
    .frame(width: 720, height: 600)
    #endif
}
