import SwiftUI

struct ModelCenterView: View {
    let library: LocalModelLibrary
    let isPresentedAsSheet: Bool
    let onSelectInstalledModel: ((LocalModel) -> Void)?
    /// Without it the screen shows no memory bar.
    let deviceMemory: ModelDeviceMemory?

    private let initialSearchText: String
    private let initialKind: LocalModelKind

    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: ModelCenterViewModel
    @State private var filters = ModelCatalogFilters()
    @AppStorage(ContentPolicy.showsUnfilteredModelsKey) private var showsUnfiltered = false
    @State private var isWide = false
    @State private var selectedModel: ModelCatalogEntry?
    @State private var presentedModel: ModelCatalogEntry?
    @State private var isSetupGuidePresented = false
    @State private var isDownloadsPresented = false
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    /// Below this width the catalog is a single list and details open in a sheet.
    private nonisolated static let twoColumnWidth: CGFloat = 700

    init(
        library: LocalModelLibrary,
        initialSearchText: String = "",
        initialKind: LocalModelKind = .text,
        isPresentedAsSheet: Bool = true,
        previewModels: [ModelCatalogEntry]? = nil,
        viewModel: ModelCenterViewModel? = nil,
        onSelectInstalledModel: ((LocalModel) -> Void)? = nil,
        deviceMemory: ModelDeviceMemory? = nil
    ) {
        self.library = library
        self.isPresentedAsSheet = isPresentedAsSheet
        self.onSelectInstalledModel = onSelectInstalledModel
        self.deviceMemory = deviceMemory
        self.initialSearchText = initialSearchText
        self.initialKind = initialKind
        _viewModel = State(initialValue: viewModel ?? previewModels.map {
            ModelCenterViewModel(previewModels: $0, searchText: initialSearchText, kind: initialKind)
        } ?? ModelCenterViewModel(searchText: initialSearchText, kind: initialKind))
    }

    var body: some View {
        if isPresentedAsSheet {
            NavigationStack {
                catalog
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { dismiss() }
                        }
                    }
            }
            #if os(macOS)
            .frame(minWidth: 860, minHeight: 640)
            #endif
        } else {
            catalog
        }
    }

    private var catalog: some View {
        let items = filters.apply(to: ContentPolicy.listed(viewModel.models, showsUnfiltered: showsUnfiltered), physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory)

        return VStack(spacing: 0) {
            if let deviceMemory {
                ModelDeviceMemoryHeader(memory: deviceMemory)
                    .padding(.horizontal, LocalMLXTheme.Spacing.sm)
                    .padding(.vertical, LocalMLXTheme.Spacing.xs)
                Divider()
            }
            HStack(spacing: 0) {
                listColumn(items: items)
                    .frame(width: isWide ? 360 : nil)
                if isWide {
                    Divider()
                    detailColumn(items: items)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .background(LocalMLXTheme.Surface.canvas)
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.size.width >= Self.twoColumnWidth
        } action: { wide in
            isWide = wide
        }
        .environment(\.loadsPublisherAvatars, !viewModel.isPreview)
        .localizedNavigationTitle("Discover")
        .toolbar { toolbarContent }
        .onAppear {
            // A shared view model keeps its last query; a requested one replaces it.
            if !initialSearchText.isEmpty, viewModel.downloadingModelID == nil {
                viewModel.kind = initialKind
                viewModel.searchText = initialSearchText
            }
        }
        .onDisappear { viewModel.dismissDownloadMessage() }
        .task {
            if viewModel.models.isEmpty, !viewModel.isSearching { viewModel.search() }
        }
        .onChange(of: viewModel.searchText) { viewModel.search() }
        .onChange(of: viewModel.kind) { viewModel.search() }
        .onChange(of: viewModel.selectedOrganization) { viewModel.search() }
        .modelDownloadConfirmation(viewModel, library: library, isActive: presentedModel == nil)
        .sheet(item: $presentedModel) { entry in
            ModelCatalogDetailSheet(detail: detail(for: entry))
                .modelDownloadConfirmation(viewModel, library: library)
        }
        .sheet(isPresented: $isSetupGuidePresented) {
            ModelSetupWizardView { kind, query in
                resetFilters()
                selectedModel = nil
                viewModel.kind = kind
                viewModel.searchText = query
                viewModel.search()
                isSetupGuidePresented = false
            }
        }
    }

    // MARK: - List column

    private func listColumn(items: [ModelCatalogEntry]) -> some View {
        ModelCatalogListColumn(
            viewModel: viewModel,
            filters: $filters,
            library: library,
            items: items,
            highlightedID: isWide ? selection(in: items)?.id : nil,
            showsBudgetGauge: !showsDeviceMemoryBar,
            showsUnfiltered: showsUnfiltered,
            onSelect: { model in
                selectedModel = model
                if !isWide { presentedModel = model }
            },
            onBrowse: { selectedModel = nil },
            onReset: resetFilters,
            onRetryDownload: retryDownload,
            onUseDownload: useCompletedDownload
        )
    }

    /// The device memory bar above the catalog is drawn on compact widths only.
    private var showsDeviceMemoryBar: Bool {
        #if os(iOS)
        deviceMemory != nil && horizontalSizeClass == .compact
        #else
        false
        #endif
    }

    // MARK: - Detail

    private func selection(in items: [ModelCatalogEntry]) -> ModelCatalogEntry? {
        guard let selectedModel else { return items.first }
        // Keep showing the chosen model while a new search replaces the list.
        return items.first { $0.id == selectedModel.id } ?? selectedModel
    }

    @ViewBuilder
    private func detailColumn(items: [ModelCatalogEntry]) -> some View {
        if let model = selection(in: items) {
            detail(for: model)
                .id(model.id)
        } else {
            VStack(spacing: 14) {
                PointerFollowingAvatar(size: 96, mood: viewModel.isSearching ? .thinking : .idle)
                Text("Choose a model to see its details.")
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
            }
        }
    }

    private func detail(for entry: ModelCatalogEntry) -> ModelCatalogDetailView {
        let model = viewModel.models.first { $0.id == entry.id } ?? entry
        return ModelCatalogDetailView(
            model: model,
            installedModel: library.models.first { $0.name == model.id },
            isDownloading: viewModel.downloadingModelID == model.id,
            isAnyDownloadInProgress: viewModel.downloadingModelID != nil || viewModel.isCheckingDownload,
            isFinalizingDownload: viewModel.isFinalizingDownload,
            progress: viewModel.downloadProgress,
            hasDownloadFailed: viewModel.failedDownloadModelID == model.id,
            onDownload: { viewModel.requestDownload(model, into: library) },
            onCancel: { viewModel.cancelDownload() },
            onRetry: { retryDownload() },
            onUseInstalled: { installed in
                presentedModel = nil
                library.selectModel(installed)
                if installed.name == viewModel.completedModelID { viewModel.dismissCompletedDownload() }
                onSelectInstalledModel?(installed)
            },
            loadsReadme: !viewModel.isPreview
        )
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button {
                isSetupGuidePresented = true
            } label: {
                Label("Help Me Choose", systemImage: "wand.and.stars")
            }
            .disabled(viewModel.downloadingModelID != nil)
        }
        .visibilityPriority(.low)
        if let downloadingID = viewModel.downloadingModelID {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isDownloadsPresented = true
                } label: {
                    Label("Downloads", systemImage: "arrow.down.circle")
                }
                .popover(isPresented: $isDownloadsPresented) {
                    ModelDownloadDetailView(modelID: downloadingID, modelCenter: viewModel)
                    .padding(16)
                    .frame(width: 300)
                    .presentationCompactAdaptation(.popover)
                }
            }
            .visibilityPriority(.high)
        }
    }

    // MARK: - Actions

    private func useCompletedDownload() {
        guard let model = viewModel.useCompletedDownload(in: library) else { return }
        onSelectInstalledModel?(model)
    }

    private func retryDownload() {
        viewModel.retryDownload(into: library)
    }

    private func resetFilters() {
        filters = ModelCatalogFilters()
        viewModel.kind = .text
        viewModel.selectedOrganization = ""
        viewModel.searchText = ""
    }
}

private let catalogPreviewModels: [ModelCatalogEntry] = [
    ModelCatalogEntry(
        id: "mlx-community/Qwen3-0.6B-4bit",
        kind: .text,
        author: "mlx-community",
        revision: "main",
        downloadFiles: ["config.json", "model.safetensors", "tokenizer.json"],
        estimatedSizeBytes: 350_000_000,
        estimatedWeightBytes: 335_000_000,
        parameterCount: 600_000_000,
        license: "apache-2.0",
        maximumContextTokens: 32_768,
        estimatedKVCacheBytesPerToken: nil,
        downloads: 125_400,
        likes: 410
    ),
    ModelCatalogEntry(
        id: "mlx-community/Qwen3-4B-4bit",
        kind: .text,
        author: "mlx-community",
        revision: "main",
        downloadFiles: ["config.json", "model.safetensors", "tokenizer.json"],
        estimatedSizeBytes: 2_350_000_000,
        estimatedWeightBytes: 2_300_000_000,
        parameterCount: 4_000_000_000,
        license: "apache-2.0",
        maximumContextTokens: 32_768,
        estimatedKVCacheBytesPerToken: nil,
        downloads: 42_500,
        likes: 180
    ),
]

#Preview("Model Catalog") {
    NavigationStack {
        ModelCenterView(
            library: LocalModelLibrary(previewModels: []),
            isPresentedAsSheet: false,
            previewModels: catalogPreviewModels
        )
    }
    #if os(macOS)
    .frame(width: 1000, height: 680)
    #endif
}

#Preview("Model Catalog, family") {
    NavigationStack {
        ModelCenterView(
            library: LocalModelLibrary(previewModels: []),
            initialSearchText: "Qwen",
            isPresentedAsSheet: false,
            previewModels: catalogPreviewModels
        )
    }
    #if os(macOS)
    .frame(width: 1000, height: 680)
    #endif
}
