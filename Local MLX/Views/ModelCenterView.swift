import SwiftUI

private enum ModelCuratedSection: String, CaseIterable, Identifiable {
    case all
    case likelyFit
    case coding
    case reasoning
    case lightweight
    case largerModels

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .all: "All Models"
        case .likelyFit: "Likely fits"
        case .coding: "Best for Coding"
        case .reasoning: "Reasoning"
        case .lightweight: "Lightweight"
        case .largerModels: "Larger Models"
        }
    }

    func matches(_ model: ModelCatalogEntry, physicalMemoryBytes: UInt64) -> Bool {
        let fit = ModelCenterCatalogPolicy.memoryFit(
            weightBytes: model.estimatedWeightBytes,
            physicalMemoryBytes: physicalMemoryBytes
        )
        let size = ModelCenterCatalogPolicy.downloadSortSize(
            estimatedSizeBytes: model.estimatedSizeBytes,
            estimatedWeightBytes: model.estimatedWeightBytes
        ) ?? 0

        switch self {
        case .all:
            return true
        case .likelyFit:
            return fit == .likelyFits
        case .coding:
            return ModelCenterCatalogPolicy.isCodingModel(repositoryID: model.id, tags: model.tags)
        case .reasoning:
            return ModelCenterCatalogPolicy.isReasoningModel(repositoryID: model.id, tags: model.tags)
        case .lightweight:
            return ModelCenterCatalogPolicy.isLightweightModel(
                parameterCount: model.parameterCount,
                weightBytes: model.estimatedWeightBytes ?? model.estimatedSizeBytes
            )
        case .largerModels:
            return size >= 7_500_000_000 && (fit == .likelyFits || fit == .tight)
        }
    }
}

private enum ModelCatalogSortOrder: String, CaseIterable, Identifiable {
    case downloads
    case likes
    case smallest
    case largestContext

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .downloads: "Most downloads"
        case .likes: "Most likes"
        case .smallest: "Smallest download"
        case .largestContext: "Largest context"
        }
    }
}

struct ModelCenterView: View {
    let library: LocalModelLibrary
    let isPresentedAsSheet: Bool
    let onSelectInstalledModel: ((LocalModel) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: ModelCenterViewModel
    @State private var selectedCuratedSection: ModelCuratedSection = .all
    @State private var quantizationFilter: ModelCenterCatalogPolicy.ModelQuantizationCategory = .all
    @State private var sortOrder: ModelCatalogSortOrder = .downloads
    @ScaledMetric(relativeTo: .caption) private var filterLabelWidth: CGFloat = 92
    @State private var onlyCompatibleRAM = false
    @State private var maxSizeGB: Double = 0
    @State private var selectedCatalogModel: ModelCatalogEntry?
    @State private var isSetupGuidePresented = false

    private let organizationOptions: [(label: String, author: String)] = [
        ("All organizations", ""),
        ("mlx-community", "mlx-community"),
        ("lmstudio-community", "lmstudio-community"),
        ("Qwen", "Qwen"),
        ("prism-ml", "prism-ml"),
    ]

    private let familyChips: [(label: String, query: String)] = [
        ("All", ""),
        ("Qwen", "qwen"),
        ("Llama", "llama"),
        ("Gemma", "gemma"),
        ("Mistral", "mistral"),
        ("DeepSeek", "deepseek"),
        ("Phi", "phi"),
        ("Bonsai", "bonsai"),
    ]

    init(
        library: LocalModelLibrary,
        initialSearchText: String = "",
        initialKind: LocalModelKind = .text,
        isPresentedAsSheet: Bool = true,
        previewModels: [ModelCatalogEntry]? = nil,
        onSelectInstalledModel: ((LocalModel) -> Void)? = nil
    ) {
        self.library = library
        self.isPresentedAsSheet = isPresentedAsSheet
        self.onSelectInstalledModel = onSelectInstalledModel
        if let previewModels {
            _viewModel = State(
                initialValue: ModelCenterViewModel(
                    previewModels: previewModels,
                    searchText: initialSearchText,
                    kind: initialKind
                )
            )
        } else {
            _viewModel = State(
                initialValue: ModelCenterViewModel(searchText: initialSearchText, kind: initialKind)
            )
        }
    }

    private var hasActiveFilters: Bool {
        selectedCuratedSection != .all
            || quantizationFilter != .all
            || onlyCompatibleRAM
            || maxSizeGB > 0
            || !viewModel.selectedOrganization.isEmpty
            || !viewModel.searchText.isEmpty
    }

    private var filteredAndSortedModels: [ModelCatalogEntry] {
        let physicalMemory = ProcessInfo.processInfo.physicalMemory
        let filtered = viewModel.models.filter { entry in
            guard selectedCuratedSection.matches(entry, physicalMemoryBytes: physicalMemory) else { return false }
            guard quantizationFilter.matches(repositoryID: entry.id) else { return false }
            if onlyCompatibleRAM {
                let fit = ModelCenterCatalogPolicy.memoryFit(
                    weightBytes: entry.estimatedWeightBytes,
                    physicalMemoryBytes: physicalMemory
                )
                guard fit == .likelyFits || fit == .tight else { return false }
            }
            if maxSizeGB > 0 {
                guard let knownBytes = ModelCenterCatalogPolicy.downloadSortSize(
                    estimatedSizeBytes: entry.estimatedSizeBytes,
                    estimatedWeightBytes: entry.estimatedWeightBytes
                ) else {
                    return false
                }
                let limitBytes = Int64(maxSizeGB * 1_000_000_000)
                guard knownBytes <= limitBytes else { return false }
            }
            return true
        }

        return filtered.sorted { lhs, rhs in
            switch sortOrder {
            case .downloads:
                return (lhs.downloads ?? 0) > (rhs.downloads ?? 0)
            case .likes:
                return (lhs.likes ?? 0) > (rhs.likes ?? 0)
            case .smallest:
                let lhsSize = ModelCenterCatalogPolicy.downloadSortSize(
                    estimatedSizeBytes: lhs.estimatedSizeBytes,
                    estimatedWeightBytes: lhs.estimatedWeightBytes
                )
                let rhsSize = ModelCenterCatalogPolicy.downloadSortSize(
                    estimatedSizeBytes: rhs.estimatedSizeBytes,
                    estimatedWeightBytes: rhs.estimatedWeightBytes
                )
                switch (lhsSize, rhsSize) {
                case let (l?, r?):
                    return l < r
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                case (nil, nil):
                    return (lhs.downloads ?? 0) > (rhs.downloads ?? 0)
                }
            case .largestContext:
                let lCtx = ModelCenterCatalogPolicy.estimatedContextTokens(for: lhs) ?? 0
                let rCtx = ModelCenterCatalogPolicy.estimatedContextTokens(for: rhs) ?? 0
                return lCtx > rCtx
            }
        }
    }

    var body: some View {
        Group {
            if isPresentedAsSheet {
                NavigationStack {
                    mainBody
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Close") { dismiss() }
                            }
                        }
                }
                #if os(macOS)
                .frame(minWidth: 760, minHeight: 640)
                #endif
            } else {
                mainBody
                    .navigationTitle("Discover")
            }
        }
    }

    private var mainBody: some View {
        @Bindable var viewModel = viewModel
        let items = filteredAndSortedModels

        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                filterHeader(viewModel: viewModel, resultCount: items.count)

                if viewModel.isSearching {
                    HStack(spacing: LocalMLXTheme.Spacing.sm) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Searching Hugging Face…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 10)
                }

                statusNotices(viewModel: viewModel)

                catalogContent(items: items)
            }
            .frame(maxWidth: LocalMLXTheme.wideContentWidth, alignment: .topLeading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollIndicators(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LocalMLXTheme.canvasBackground)
        .task {
            if viewModel.models.isEmpty {
                viewModel.search()
            }
        }
        .onChange(of: viewModel.searchText) {
            viewModel.search()
        }
        .onChange(of: viewModel.kind) {
            viewModel.search()
        }
        .onChange(of: viewModel.selectedOrganization) {
            viewModel.search()
        }
        .sheet(item: $selectedCatalogModel) { entry in
            let liveModel = viewModel.models.first(where: { $0.id == entry.id }) ?? entry
            ModelCatalogDetailSheet(
                model: liveModel,
                installedModel: library.models.first(where: { $0.name == liveModel.id }),
                isDownloading: viewModel.downloadingModelID == liveModel.id,
                isAnyDownloadInProgress: viewModel.downloadingModelID != nil,
                isFinalizingDownload: viewModel.isFinalizingDownload,
                progress: viewModel.downloadProgress,
                hasDownloadFailed: viewModel.failedDownloadModelID == liveModel.id,
                onDownload: { viewModel.download(liveModel, into: library) },
                onCancel: { viewModel.cancelDownload() },
                onRetry: {
                    viewModel.dismissDownloadError()
                    viewModel.retryDownload(into: library)
                },
                onUseInstalled: { installed in
                    selectedCatalogModel = nil
                    library.selectModel(installed)
                    onSelectInstalledModel?(installed)
                }
            )
        }
        .sheet(isPresented: $isSetupGuidePresented) {
            ModelSetupWizardView { kind, query in
                selectedCuratedSection = .all
                quantizationFilter = .all
                onlyCompatibleRAM = false
                maxSizeGB = 0
                viewModel.selectedOrganization = ""
                viewModel.kind = kind
                viewModel.searchText = query
                viewModel.search()
                isSetupGuidePresented = false
            }
        }
    }

    @ViewBuilder
    private func statusNotices(viewModel: ModelCenterViewModel) -> some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            if let downloadError = viewModel.downloadError {
                LocalMLXInlineNotice(
                    tone: .error,
                    title: "Model Download Failed",
                    message: downloadError,
                    actionTitle: viewModel.canRetryDownload ? "Retry Download" : nil,
                    onAction: viewModel.canRetryDownload ? {
                        viewModel.dismissDownloadError()
                        viewModel.retryDownload(into: library)
                    } : nil,
                    onDismiss: { viewModel.dismissDownloadError() }
                )
            } else if let downloadMessage = viewModel.downloadMessage {
                LocalMLXInlineNotice(
                    tone: viewModel.wasLastDownloadCancelled ? .info : .success,
                    title: viewModel.wasLastDownloadCancelled ? "Download Cancelled" : "Download Complete",
                    message: downloadMessage
                )
            }

            if let searchError = viewModel.searchError, !viewModel.models.isEmpty {
                let canRetryMore = !viewModel.isLoadingMore
                    && !viewModel.isHydratingSizes
                    && viewModel.downloadingModelID == nil
                LocalMLXInlineNotice(
                    tone: .warning,
                    title: "Couldn't Load More Models",
                    message: searchError,
                    actionTitle: canRetryMore ? "Retry" : nil,
                    onAction: canRetryMore ? { viewModel.loadMore() } : nil
                )
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, (viewModel.downloadError != nil || viewModel.downloadMessage != nil || (viewModel.searchError != nil && !viewModel.models.isEmpty)) ? 10 : 0)
    }

    private func filterHeader(viewModel: ModelCenterViewModel, resultCount: Int) -> some View {
        @Bindable var viewModel = viewModel

        return VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            LocalMLXPageHeader(
                "Discover Models",
                subtitle: "Browse public MLX repositories on Hugging Face. Pre-checks inspect files and metadata; final loadability is validated by MLX on load."
            ) {
                Button {
                    isSetupGuidePresented = true
                } label: {
                    Label("Help Me Choose", systemImage: "wand.and.stars")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.downloadingModelID != nil)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: LocalMLXTheme.Spacing.md) {
                    Picker("Model Type", selection: $viewModel.kind) {
                        Text("Text").tag(LocalModelKind.text)
                        Text("Vision").tag(LocalModelKind.vision)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(minWidth: 140, maxWidth: 210)
                    .disabled(viewModel.downloadingModelID != nil)

                    searchField(viewModel: viewModel)
                }

                VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
                    Picker("Model Type", selection: $viewModel.kind) {
                        Text("Text").tag(LocalModelKind.text)
                        Text("Vision").tag(LocalModelKind.vision)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .disabled(viewModel.downloadingModelID != nil)

                    searchField(viewModel: viewModel)
                }
            }

            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
                filterRow("Collection") {
                    LocalMLXFlowLayout(spacing: 8, lineSpacing: 6) {
                        ForEach(ModelCuratedSection.allCases) { section in
                            LocalMLXFilterChip(
                                title: section.title,
                                isSelected: selectedCuratedSection == section
                            ) {
                                selectedCuratedSection = section
                            }
                        }
                    }
                }

                filterRow("Quantization") {
                    LocalMLXFlowLayout(spacing: 8, lineSpacing: 6) {
                        ForEach(ModelCenterCatalogPolicy.ModelQuantizationCategory.allCases) { category in
                            LocalMLXFilterChip(
                                verbatim: category.title,
                                isSelected: quantizationFilter == category
                            ) {
                                quantizationFilter = category
                            }
                        }
                    }
                }

                filterRow("Family") {
                    LocalMLXFlowLayout(spacing: 8, lineSpacing: 6) {
                        ForEach(familyChips, id: \.label) { chip in
                            let isSelected = viewModel.searchText.localizedCaseInsensitiveCompare(chip.query) == .orderedSame
                            if chip.query.isEmpty {
                                LocalMLXFilterChip(title: "All", isSelected: isSelected) {
                                    viewModel.searchText = chip.query
                                }
                            } else {
                                LocalMLXFilterChip(verbatim: chip.label, isSelected: isSelected) {
                                    viewModel.searchText = chip.query
                                }
                            }
                        }
                    }
                }
            }
            .disabled(viewModel.downloadingModelID != nil)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: LocalMLXTheme.Spacing.md) {
                    organizationPicker(viewModel: viewModel)
                    maxSizeMenu
                    sortPicker
                    fitsRAMToggle
                    Spacer(minLength: 0)
                    modelCountLabel(count: resultCount)
                }

                VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
                    LocalMLXFlowLayout(spacing: 10, lineSpacing: 6) {
                        organizationPicker(viewModel: viewModel)
                        maxSizeMenu
                        sortPicker
                        fitsRAMToggle
                    }
                    modelCountLabel(count: resultCount)
                }
            }
            .font(.caption)

            if maxSizeGB > 0 {
                HStack(spacing: 10) {
                    Text("Max size: ≤ \(Int(maxSizeGB)) GB")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Slider(value: $maxSizeGB, in: 2...64, step: 2)
                        .frame(maxWidth: 220)
                    Button("Clear") {
                        maxSizeGB = 0
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    /// A labelled row of filter chips; the label keeps the three chip groups
    /// readable as separate categories instead of one undifferentiated block.
    private func filterRow<Content: View>(
        _ title: LocalizedStringKey,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .top, spacing: LocalMLXTheme.Spacing.md) {
            Text(title)
                .font(LocalMLXTheme.Typography.metadata)
                .foregroundStyle(.secondary)
                .frame(minWidth: filterLabelWidth, alignment: .leading)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.top, 6)
                .accessibilityHidden(true)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(title))
    }

    private func organizationPicker(viewModel: ModelCenterViewModel) -> some View {
        @Bindable var viewModel = viewModel
        return Picker("Organization", selection: $viewModel.selectedOrganization) {
            ForEach(organizationOptions, id: \.author) { option in
                if option.author.isEmpty {
                    Text("All organizations").tag(option.author)
                } else {
                    Text(option.label).tag(option.author)
                }
            }
        }
        .pickerStyle(.menu)
        .disabled(viewModel.downloadingModelID != nil)
    }

    private var maxSizeMenu: some View {
        Menu {
            Button("Any size") { maxSizeGB = 0 }
            Divider()
            Button("≤ 4 GB") { maxSizeGB = 4 }
            Button("≤ 8 GB") { maxSizeGB = 8 }
            Button("≤ 16 GB") { maxSizeGB = 16 }
            Button("≤ 32 GB") { maxSizeGB = 32 }
        } label: {
            if maxSizeGB > 0 {
                Text("≤ \(Int(maxSizeGB)) GB")
            } else {
                Text("Any size")
            }
        }
        .menuStyle(.borderlessButton)
    }

    private var sortPicker: some View {
        Picker("Sort", selection: $sortOrder) {
            ForEach(ModelCatalogSortOrder.allCases) { option in
                Text(option.title).tag(option)
            }
        }
        .pickerStyle(.menu)
    }

    private var physicalMemoryLabel: String {
        ByteCountFormatter.string(
            fromByteCount: Int64(clamping: ProcessInfo.processInfo.physicalMemory),
            countStyle: .memory
        )
    }

    private var fitsRAMToggle: some View {
        Toggle("Fits est. RAM (\(physicalMemoryLabel))", isOn: $onlyCompatibleRAM)
#if os(macOS)
            .toggleStyle(.checkbox)
#else
            .toggleStyle(.button)
            .controlSize(.small)
#endif
    }

    private func modelCountLabel(count: Int) -> some View {
        HStack(spacing: 6) {
            if viewModel.isHydratingSizes {
                ProgressView()
                    .controlSize(.mini)
                Text("Checking sizes…")
                    .foregroundStyle(.secondary)
            }
            Text("\(count) models")
                .monospacedDigit()
                .foregroundStyle(.secondary)
            if hasActiveFilters {
                Button("Reset Filters") {
                    resetFilters()
                }
                .buttonStyle(.borderless)
            }
        }
        .font(.caption)
    }

    @ViewBuilder
    private func catalogContent(items: [ModelCatalogEntry]) -> some View {
        if viewModel.models.isEmpty, viewModel.isSearching {
            ContentUnavailableView {
                Label(
                    viewModel.kind == .vision ? "Searching Vision Models" : "Searching Models",
                    systemImage: "sparkle.magnifyingglass"
                )
            } description: {
                Text(viewModel.kind == .vision
                    ? "Looking for public MLX vision models with a supported architecture."
                    : "Looking for public text models with MLX weights and supported architectures.")
            }
            .frame(maxWidth: .infinity, minHeight: 280)
        } else if items.isEmpty, viewModel.isLoadingMore {
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.large)
                Text("Loading more models…")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 280)
        } else if let searchError = viewModel.searchError, viewModel.models.isEmpty {
            ContentUnavailableView {
                Label("Hugging Face Unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(searchError)
            } actions: {
                Button("Retry") { viewModel.search() }
                    .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity, minHeight: 280)
        } else if items.isEmpty, (onlyCompatibleRAM || maxSizeGB > 0), viewModel.isHydratingSizes {
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.large)
                Text("Checking model sizes and RAM fit…")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 280)
        } else if items.isEmpty {
            ContentUnavailableView {
                Label("No Compatible Models Found", systemImage: "shippingbox")
            } description: {
                Text(viewModel.kind == .vision
                    ? "Try adjusting your filters or search query for public MLX vision repositories."
                    : "Try adjusting your filters or search query for public MLX text repositories.")
            } actions: {
                if hasActiveFilters {
                    Button("Reset Filters", action: resetFilters)
                        .buttonStyle(.borderedProminent)
                        .tint(LocalMLXTheme.accent)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 280)
        } else {
            let installedByName = Dictionary(
                library.models.map { ($0.name, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            LazyVStack(spacing: 0) {
                ForEach(items) { model in
                    let installed = installedByName[model.id]
                    ModelCatalogRow(
                        model: model,
                        installedModel: installed,
                        isDownloading: viewModel.downloadingModelID == model.id,
                        isAnyDownloadInProgress: viewModel.downloadingModelID != nil,
                        isFinalizingDownload: viewModel.isFinalizingDownload,
                        isHydratingMetadata: viewModel.isHydratingSizes,
                        progress: viewModel.downloadProgress,
                        hasDownloadFailed: viewModel.failedDownloadModelID == model.id,
                        onSelectCard: { selectedCatalogModel = model },
                        onUseInstalled: { localModel in
                            library.selectModel(localModel)
                            onSelectInstalledModel?(localModel)
                        },
                        onDownload: { viewModel.download(model, into: library) },
                        onCancel: { viewModel.cancelDownload() },
                        onRetry: {
                            viewModel.dismissDownloadError()
                            viewModel.retryDownload(into: library)
                        }
                    )
                }

                if viewModel.canLoadMore {
                    HStack {
                        Spacer()
                        if viewModel.isLoadingMore {
                            ProgressView("Loading more models…")
                                .controlSize(.small)
                        } else {
                            Button("Load More Models") {
                                viewModel.loadMore()
                            }
                            .buttonStyle(.bordered)
                            .disabled(
                                viewModel.isHydratingSizes
                                    || viewModel.downloadingModelID != nil
                            )
                        }
                        Spacer()
                    }
                    .padding(.vertical, 12)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
        }
    }

    private func searchField(viewModel: ModelCenterViewModel) -> some View {
        @Bindable var viewModel = viewModel

        return HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(
                viewModel.kind == .vision ? "Search MLX vision models" : "Search MLX text models",
                text: $viewModel.searchText
            )
            .textFieldStyle(.plain)
            .onSubmit { viewModel.search() }

            if !viewModel.searchText.isEmpty {
                Button {
                    viewModel.searchText = ""
                    viewModel.search()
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

    private func resetFilters() {
        selectedCuratedSection = .all
        quantizationFilter = .all
        onlyCompatibleRAM = false
        maxSizeGB = 0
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
    .frame(width: 960, height: 680)
    #endif
}
