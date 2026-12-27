import SwiftUI

private enum ModelBrowseMode: Hashable {
    case families, models
}

struct ModelCenterView: View {
    let library: LocalModelLibrary
    let isPresentedAsSheet: Bool
    let onSelectInstalledModel: ((LocalModel) -> Void)?

    private let initialSearchText: String
    private let initialKind: LocalModelKind

    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: ModelCenterViewModel
    @State private var filters = ModelCatalogFilters()
    @AppStorage(ContentPolicy.showsUnfilteredModelsKey) private var showsUnfiltered = false
    @State private var browseMode: ModelBrowseMode
    @State private var isWide = false
    @State private var selectedModel: ModelCatalogEntry?
    @State private var presentedModel: ModelCatalogEntry?
    @State private var isSetupGuidePresented = false
    @State private var isDownloadsPresented = false

    private static let organizations = ["mlx-community", "lmstudio-community", "Qwen", "prism-ml"]
    /// Below this width the catalog is a single list and details open in a sheet.
    private nonisolated static let twoColumnWidth: CGFloat = 700

    init(
        library: LocalModelLibrary,
        initialSearchText: String = "",
        initialKind: LocalModelKind = .text,
        isPresentedAsSheet: Bool = true,
        previewModels: [ModelCatalogEntry]? = nil,
        viewModel: ModelCenterViewModel? = nil,
        onSelectInstalledModel: ((LocalModel) -> Void)? = nil
    ) {
        self.library = library
        self.isPresentedAsSheet = isPresentedAsSheet
        self.onSelectInstalledModel = onSelectInstalledModel
        self.initialSearchText = initialSearchText
        self.initialKind = initialKind
        _viewModel = State(initialValue: viewModel ?? previewModels.map {
            ModelCenterViewModel(previewModels: $0, searchText: initialSearchText, kind: initialKind)
        } ?? ModelCenterViewModel(searchText: initialSearchText, kind: initialKind))
        _browseMode = State(initialValue: initialSearchText.isEmpty ? .families : .models)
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

        return HStack(spacing: 0) {
            listColumn(items: items)
                .frame(width: isWide ? 330 : nil)
            if isWide {
                Divider()
                detailColumn(items: items)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(LocalMLXTheme.canvasBackground)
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
            if !viewModel.searchText.isEmpty { browseMode = .models }
        }
        .onDisappear { viewModel.dismissDownloadMessage() }
        .task {
            if viewModel.models.isEmpty, !viewModel.isSearching { viewModel.search() }
        }
        .onChange(of: viewModel.searchText) {
            if !viewModel.searchText.isEmpty { browseMode = .models }
            viewModel.search()
        }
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
                browseMode = .models
                viewModel.kind = kind
                viewModel.searchText = query
                viewModel.search()
                isSetupGuidePresented = false
            }
        }
    }

    // MARK: - List column

    private func listColumn(items: [ModelCatalogEntry]) -> some View {
        VStack(spacing: LocalMLXTheme.Spacing.sm) {
            VStack(spacing: LocalMLXTheme.Spacing.sm) {
                searchField
                Picker("Browse", selection: $browseMode) {
                    Text("Families").tag(ModelBrowseMode.families)
                    Text("All Models").tag(ModelBrowseMode.models)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if browseMode == .models {
                    resultsHeader(count: items.count)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    statusNotices
                    switch browseMode {
                    case .families: familyList
                    case .models: results(items: items)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 12)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            #if os(iOS)
            .toolbarMinimizationBehavior(.onScrollDown, for: .navigationBar)
            #endif
        }
    }

    private var searchField: some View {
        @Bindable var viewModel = viewModel

        return HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(
                viewModel.kind == .vision ? "Search MLX vision models" : "Search MLX text models",
                text: $viewModel.searchText
            )
            .textFieldStyle(.plain)
            .autocorrectionDisabled()
            .onSubmit { viewModel.search() }

            if !viewModel.searchText.isEmpty {
                Button {
                    viewModel.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear Search")
            }
        }
        .disabled(viewModel.downloadingModelID != nil)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .localMLXGlass(in: Capsule(), interactive: true)
    }

    private func resultsHeader(count: Int) -> some View {
        HStack(spacing: 8) {
            Text("\(count) models")
                .monospacedDigit()
            if viewModel.isHydratingSizes {
                ProgressView()
                    .controlSize(.mini)
                    .accessibilityLabel("Checking sizes…")
            }
            Spacer()
            if filters.isFiltering || !viewModel.selectedOrganization.isEmpty {
                Button("Reset Filters") { resetFilters() }
                    .buttonStyle(.borderless)
            }
            filterMenu
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private var filterMenu: some View {
        @Bindable var viewModel = viewModel

        return Menu {
            Picker("Model Type", selection: $viewModel.kind) {
                Text("Text").tag(LocalModelKind.text)
                Text("Vision").tag(LocalModelKind.vision)
            }
            Picker("Sort", selection: $filters.sort) {
                ForEach(ModelCatalogSortOrder.allCases) { Text($0.title).tag($0) }
            }
            Picker("Collection", selection: $filters.section) {
                ForEach(ModelCuratedSection.allCases) { Text($0.title).tag($0) }
            }
            Picker("Quantization", selection: $filters.quantization) {
                ForEach(ModelCenterCatalogPolicy.ModelQuantizationCategory.allCases) {
                    Text(verbatim: $0.title).tag($0)
                }
            }
            Picker("Organization", selection: $viewModel.selectedOrganization) {
                Text("All organizations").tag("")
                ForEach(Self.organizations, id: \.self) { Text(verbatim: $0).tag($0) }
            }
            Picker("Max size", selection: $filters.maxSizeGB) {
                Text("Any size").tag(0.0)
                ForEach([4.0, 8, 16, 32], id: \.self) { Text("≤ \(Int($0)) GB").tag($0) }
            }
            Toggle("Fits est. RAM (\(physicalMemoryLabel))", isOn: $filters.onlyFitsMemory)
        } label: {
            Label("Filter and Sort", systemImage: "line.3.horizontal.decrease.circle")
                .labelStyle(.iconOnly)
                .font(.body)
                .localMLXTouchTarget()
        }
        .pickerStyle(.menu)
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(viewModel.downloadingModelID != nil)
    }

    @ViewBuilder
    private var familyList: some View {
        DeviceRecommendationsSection(installedNames: Set(library.models.map(\.name))) { recommendation in
            browseMode = .models
            viewModel.kind = recommendation.useCase.modelKind
            viewModel.searchText = recommendation.name
        }
        ForEach(ModelFamily.available()) { family in
            ModelFamilyRow(
                family: family,
                installedCount: library.models.count { ModelFamily.matching(repositoryID: $0.name) == family }
            ) {
                browseMode = .models
                viewModel.searchText = family.query
            }
            Divider()
                .padding(.leading, 68)
        }
    }

    @ViewBuilder
    private func results(items: [ModelCatalogEntry]) -> some View {
        if items.isEmpty, viewModel.isSearching || viewModel.isLoadingMore {
            ProgressView("Searching Hugging Face…")
                .controlSize(.small)
                .frame(maxWidth: .infinity, minHeight: 240)
        } else if let error = viewModel.searchError, viewModel.models.isEmpty {
            ContentUnavailableView {
                Label("Hugging Face Unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(error)
            } actions: {
                Button("Retry") { viewModel.search() }
            }
        } else if items.isEmpty {
            ContentUnavailableView {
                Label("No Compatible Models Found", systemImage: "shippingbox")
            } description: {
                Text(viewModel.kind == .vision
                    ? "Try adjusting your filters or search query for public MLX vision repositories."
                    : "Try adjusting your filters or search query for public MLX text repositories.")
            } actions: {
                Button("Reset Filters") { resetFilters() }
            }
        } else {
            let installedNames = Set(library.models.map(\.name))
            let highlightedID = isWide ? selection(in: items)?.id : nil
            ForEach(items) { model in
                ModelCatalogRow(
                    model: model,
                    isInstalled: installedNames.contains(model.id),
                    isDownloading: viewModel.downloadingModelID == model.id,
                    isSelected: highlightedID == model.id
                ) {
                    selectedModel = model
                    if !isWide { presentedModel = model }
                }
            }

            if !showsUnfiltered {
                Text("Uncensored models are hidden. You can show them in Settings, under Privacy & About.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if viewModel.canLoadMore {
                Group {
                    if viewModel.isLoadingMore {
                        ProgressView("Loading more models…")
                            .controlSize(.small)
                    } else {
                        Button("Load More Models") { viewModel.loadMore() }
                            .buttonStyle(.bordered)
                            .disabled(viewModel.isHydratingSizes || viewModel.downloadingModelID != nil)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
        }
    }

    @ViewBuilder
    private var statusNotices: some View {
        if let downloadError = viewModel.downloadError {
            LocalMLXInlineNotice(
                tone: .error,
                title: "Model Download Failed",
                message: downloadError,
                actionTitle: viewModel.canRetryDownload ? "Retry Download" : nil,
                onAction: viewModel.canRetryDownload ? { retryDownload() } : nil,
                onDismiss: { viewModel.dismissDownloadError() }
            )
        } else if let message = viewModel.downloadMessage {
            let canUse = viewModel.completedModel(in: library) != nil
            LocalMLXInlineNotice(
                tone: viewModel.wasLastDownloadCancelled ? .info : .success,
                title: viewModel.wasLastDownloadCancelled ? "Download Cancelled" : "Download Complete",
                message: message,
                actionTitle: canUse ? "Use in Chat" : nil,
                onAction: canUse ? { useCompletedDownload() } : nil
            )
        }

        if let searchError = viewModel.searchError, !viewModel.models.isEmpty {
            LocalMLXInlineNotice(
                tone: .warning,
                title: "Couldn't Load More Models",
                message: searchError
            )
        }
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
                    .foregroundStyle(.secondary)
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

    private var physicalMemoryLabel: String {
        formattedBytes(Int64(clamping: ProcessInfo.processInfo.physicalMemory), style: .memory)
    }

    private func useCompletedDownload() {
        guard let model = viewModel.useCompletedDownload(in: library) else { return }
        onSelectInstalledModel?(model)
    }

    private func retryDownload() {
        viewModel.retryDownload(into: library)
    }

    private func resetFilters() {
        filters = ModelCatalogFilters()
        viewModel.selectedOrganization = ""
        viewModel.searchText = ""
    }
}

#Preview("Model Catalog") {
    let previewModels = [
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
    NavigationStack {
        ModelCenterView(
            library: LocalModelLibrary(previewModels: []),
            isPresentedAsSheet: false,
            previewModels: previewModels
        )
    }
    #if os(macOS)
    .frame(width: 1000, height: 680)
    #endif
}
