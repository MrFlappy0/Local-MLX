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

private enum ModelQuantizationFilter: String, CaseIterable, Identifiable {
    case all
    case bit4
    case bit8
    case compact

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .all: "All quantizations"
        case .bit4: "4-bit"
        case .bit8: "8-bit"
        case .compact: "2/3-bit"
        }
    }

    func matches(_ model: ModelCatalogEntry) -> Bool {
        let name = model.id.lowercased()
        switch self {
        case .all:
            return true
        case .bit4:
            return name.contains("4bit") || name.contains("4-bit") || name.contains("q4")
        case .bit8:
            return name.contains("8bit") || name.contains("8-bit") || name.contains("q8")
        case .compact:
            return name.contains("2bit") || name.contains("2-bit") || name.contains("3bit") || name.contains("3-bit")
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
    @Environment(\.locale) private var locale
    @State private var viewModel: ModelCenterViewModel
    @State private var selectedCuratedSection: ModelCuratedSection = .all
    @State private var quantizationFilter: ModelQuantizationFilter = .all
    @State private var sortOrder: ModelCatalogSortOrder = .downloads
    @State private var onlyCompatibleRAM = false
    @State private var maxSizeGB: Double = 0
    @State private var selectedCatalogModel: ModelCatalogEntry?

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

    private var filteredAndSortedModels: [ModelCatalogEntry] {
        let physicalMemory = ProcessInfo.processInfo.physicalMemory
        let filtered = viewModel.models.filter { entry in
            guard selectedCuratedSection.matches(entry, physicalMemoryBytes: physicalMemory) else { return false }
            guard quantizationFilter.matches(entry) else { return false }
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

        return VStack(alignment: .leading, spacing: 0) {
            filterHeader(viewModel: viewModel)

            if viewModel.isSearching {
                ProgressView("Searching Hugging Face")
                    .controlSize(.small)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 10)
            }

            if let searchError = viewModel.searchError, !viewModel.models.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Label(searchError, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button("Retry") { viewModel.loadMore() }
                        .disabled(
                            viewModel.isLoadingMore
                                || viewModel.isHydratingSizes
                                || viewModel.downloadingModelID != nil
                        )
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 8)
            }

            if let downloadMessage = viewModel.downloadMessage {
                statusBanner(
                    downloadMessage,
                    symbol: viewModel.wasLastDownloadCancelled ? "xmark.circle" : "checkmark.circle",
                    isError: viewModel.wasLastDownloadCancelled
                )
            }

            catalogContent
        }
        .frame(maxWidth: 1_060, maxHeight: .infinity, alignment: .topLeading)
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
                onDownload: { viewModel.download(liveModel, into: library) },
                onCancel: { viewModel.cancelDownload() },
                onUseInstalled: { installed in
                    selectedCatalogModel = nil
                    library.selectModel(installed)
                    onSelectInstalledModel?(installed)
                }
            )
        }
        .alert(
            "Model Download Failed",
            isPresented: Binding(
                get: { viewModel.downloadError != nil },
                set: { if !$0 { viewModel.dismissDownloadError() } }
            )
        ) {
            if viewModel.canRetryDownload {
                Button("Retry Download", systemImage: "arrow.clockwise") {
                    viewModel.dismissDownloadError()
                    viewModel.retryDownload(into: library)
                }
            }
            Button("OK", role: .cancel) { viewModel.dismissDownloadError() }
        } message: {
            if let downloadError = viewModel.downloadError {
                Text(downloadError)
            } else {
                Text("An unexpected error occurred.")
            }
        }
    }

    private func filterHeader(viewModel: ModelCenterViewModel) -> some View {
        @Bindable var viewModel = viewModel

        return VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    Picker("Model Type", selection: $viewModel.kind) {
                        Text("Text").tag(LocalModelKind.text)
                        Text("Vision").tag(LocalModelKind.vision)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 190)
                    .disabled(viewModel.downloadingModelID != nil)

                    searchField(viewModel: viewModel)
                }

                VStack(alignment: .leading, spacing: 10) {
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

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(ModelCuratedSection.allCases) { section in
                        let isSelected = selectedCuratedSection == section
                        Button {
                            selectedCuratedSection = section
                        } label: {
                            Text(section.title)
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 5)
                                .background(
                                    isSelected ? LocalMLXTheme.accentWash : LocalMLXTheme.cardBackground,
                                    in: Capsule()
                                )
                                .overlay {
                                    Capsule().strokeBorder(
                                        isSelected ? LocalMLXTheme.accentOutline : LocalMLXTheme.outline,
                                        lineWidth: 1
                                    )
                                }
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(isSelected ? LocalMLXTheme.accent : .secondary)
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(familyChips, id: \.label) { chip in
                        let isSelected = viewModel.searchText.localizedCaseInsensitiveCompare(chip.query) == .orderedSame
                        Button {
                            viewModel.searchText = chip.query
                        } label: {
                            Group {
                                if chip.query.isEmpty {
                                    Text("All")
                                } else {
                                    Text(chip.label)
                                }
                            }
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(
                                isSelected ? LocalMLXTheme.accentWash : LocalMLXTheme.cardBackground,
                                in: Capsule()
                            )
                            .overlay {
                                Capsule().strokeBorder(
                                    isSelected ? LocalMLXTheme.accentOutline : LocalMLXTheme.outline,
                                    lineWidth: 1
                                )
                            }
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(isSelected ? LocalMLXTheme.accent : .secondary)
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .disabled(viewModel.downloadingModelID != nil)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    organizationPicker(viewModel: viewModel)
                    quantizationPicker
                    maxSizeMenu
                    sortPicker
                    fitsRAMToggle
                    Spacer()
                    modelCountLabel
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        organizationPicker(viewModel: viewModel)
                        quantizationPicker
                        maxSizeMenu
                    }
                    HStack(spacing: 10) {
                        sortPicker
                        fitsRAMToggle
                        Spacer()
                        modelCountLabel
                    }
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
        .padding(.bottom, 10)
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

    private var quantizationPicker: some View {
        Picker("Quantization", selection: $quantizationFilter) {
            ForEach(ModelQuantizationFilter.allCases) { option in
                Text(option.title).tag(option)
            }
        }
        .pickerStyle(.menu)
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
        Toggle("Fits RAM (\(physicalMemoryLabel))", isOn: $onlyCompatibleRAM)
#if os(macOS)
            .toggleStyle(.checkbox)
#else
            .toggleStyle(.button)
            .controlSize(.small)
#endif
    }

    private var modelCountLabel: some View {
        HStack(spacing: 6) {
            if viewModel.isHydratingSizes {
                ProgressView()
                    .controlSize(.mini)
                Text("Checking sizes…")
                    .foregroundStyle(.secondary)
            }
            Text("\(filteredAndSortedModels.count) models")
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .font(.caption)
    }

    @ViewBuilder
    private var catalogContent: some View {
        let items = filteredAndSortedModels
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
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if items.isEmpty, viewModel.isLoadingMore {
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.large)
                Text("Loading more models…")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let searchError = viewModel.searchError, viewModel.models.isEmpty {
            ContentUnavailableView {
                Label("Hugging Face Unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(searchError)
            } actions: {
                Button("Retry") { viewModel.search() }
                    .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if items.isEmpty, (onlyCompatibleRAM || maxSizeGB > 0), viewModel.isHydratingSizes {
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.large)
                Text("Checking model sizes and RAM fit…")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if items.isEmpty {
            ContentUnavailableView {
                Label("No Compatible Models Found", systemImage: "shippingbox")
            } description: {
                Text(viewModel.kind == .vision
                    ? "Try adjusting your filters or search query for public MLX vision repositories."
                    : "Try adjusting your filters or search query for public MLX text repositories.")
            } actions: {
                if selectedCuratedSection != .all || quantizationFilter != .all || onlyCompatibleRAM || maxSizeGB > 0 || !viewModel.selectedOrganization.isEmpty || !viewModel.searchText.isEmpty {
                    Button("Reset Filters") {
                        selectedCuratedSection = .all
                        quantizationFilter = .all
                        onlyCompatibleRAM = false
                        maxSizeGB = 0
                        viewModel.selectedOrganization = ""
                        viewModel.searchText = ""
                    }
                    .buttonStyle(.bordered)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(items) { model in
                        let installed = library.models.first(where: { $0.name == model.id })
                        ModelCatalogRow(
                            model: model,
                            installedModel: installed,
                            isDownloading: viewModel.downloadingModelID == model.id,
                            isAnyDownloadInProgress: viewModel.downloadingModelID != nil,
                            isFinalizingDownload: viewModel.isFinalizingDownload,
                            isHydratingMetadata: viewModel.isHydratingSizes,
                            progress: viewModel.downloadProgress,
                            onSelectCard: { selectedCatalogModel = model },
                            onUseInstalled: { localModel in
                                library.selectModel(localModel)
                                onSelectInstalledModel?(localModel)
                            },
                            onDownload: { viewModel.download(model, into: library) },
                            onCancel: { viewModel.cancelDownload() }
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
                        .padding(.vertical, 8)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        .background(
            LocalMLXTheme.cardBackground,
            in: RoundedRectangle(cornerRadius: LocalMLXTheme.compactCornerRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: LocalMLXTheme.compactCornerRadius, style: .continuous)
                .strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
        }
    }

    private func statusBanner(_ message: String, symbol: String, isError: Bool) -> some View {
        Label(message, systemImage: symbol)
            .font(.subheadline)
            .foregroundStyle(isError ? Color.red : Color.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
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
