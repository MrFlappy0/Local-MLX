import SwiftUI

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
    @State private var selectedFamilyChip: String = ""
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
        onSelectInstalledModel: ((LocalModel) -> Void)? = nil
    ) {
        self.library = library
        self.isPresentedAsSheet = isPresentedAsSheet
        self.onSelectInstalledModel = onSelectInstalledModel
        _viewModel = State(
            initialValue: ModelCenterViewModel(searchText: initialSearchText, kind: initialKind)
        )
    }

    private var filteredAndSortedModels: [ModelCatalogEntry] {
        let physicalMemory = ProcessInfo.processInfo.physicalMemory
        let filtered = viewModel.models.filter { entry in
            guard quantizationFilter.matches(entry) else { return false }
            if onlyCompatibleRAM {
                let fit = ModelCenterCatalogPolicy.memoryFit(
                    weightBytes: entry.estimatedWeightBytes,
                    physicalMemoryBytes: physicalMemory
                )
                guard fit == .likelyFits || fit == .tight else { return false }
            }
            if maxSizeGB > 0 {
                guard let knownBytes = entry.estimatedSizeBytes ?? entry.estimatedWeightBytes, knownBytes > 0 else {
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
                switch (lhs.estimatedSizeBytes, rhs.estimatedSizeBytes) {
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
                    ForEach(familyChips, id: \.label) { chip in
                        let isSelected = selectedFamilyChip == chip.query
                        Button {
                            selectedFamilyChip = chip.query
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
                if quantizationFilter != .all || onlyCompatibleRAM || maxSizeGB > 0 || !viewModel.selectedOrganization.isEmpty || !viewModel.searchText.isEmpty {
                    Button("Reset Filters") {
                        quantizationFilter = .all
                        onlyCompatibleRAM = false
                        maxSizeGB = 0
                        viewModel.selectedOrganization = ""
                        selectedFamilyChip = ""
                        viewModel.searchText = ""
                    }
                    .buttonStyle(.bordered)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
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
                                .onAppear {
                                    if !viewModel.isHydratingSizes {
                                        viewModel.loadMore()
                                    }
                                }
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
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(
                viewModel.kind == .vision ? "Search MLX vision models" : "Search MLX text models",
                text: Binding(
                    get: { viewModel.searchText },
                    set: {
                        viewModel.searchText = $0
                        if selectedFamilyChip != $0 {
                            selectedFamilyChip = ""
                        }
                    }
                )
            )
            .textFieldStyle(.plain)
            .onSubmit { viewModel.search() }

            if !viewModel.searchText.isEmpty {
                Button {
                    selectedFamilyChip = ""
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

private struct ModelCatalogRow: View {
    let model: ModelCatalogEntry
    let installedModel: LocalModel?
    let isDownloading: Bool
    let isAnyDownloadInProgress: Bool
    let isFinalizingDownload: Bool
    let isHydratingMetadata: Bool
    let progress: ModelCenterDownloadProgress?
    let onSelectCard: () -> Void
    let onUseInstalled: (LocalModel) -> Void
    let onDownload: () -> Void
    let onCancel: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: model.kind == .vision ? "eye.fill" : "cpu.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(LocalMLXTheme.accent)
                    .frame(width: 40, height: 40)
                    .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(model.title)
                            .font(.headline)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        if let quant = ModelCenterCatalogPolicy.quantizationLabel(for: model.id) {
                            specBadge(quant, tint: LocalMLXTheme.accent, wash: LocalMLXTheme.accentWash)
                        }

                        if let paramCount = model.parameterCount {
                            specBadge(
                                ModelCenterCatalogPolicy.formattedParameterCount(paramCount),
                                tint: .secondary,
                                wash: LocalMLXTheme.subtleFill
                            )
                        }

                        if let license = model.license {
                            specBadge(
                                license,
                                tint: .secondary,
                                wash: LocalMLXTheme.subtleFill
                            )
                        }
                    }

                    Text(model.id)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 12)

                if let installedModel {
                    Button {
                        onUseInstalled(installedModel)
                    } label: {
                        Label("Use in Chat", systemImage: "bubble.left.and.bubble.right")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                } else if isDownloading {
                    if isFinalizingDownload {
                        LocalMLXStatusPill(title: "Installing Model", symbol: "arrow.down.circle")
                    } else {
                        Button("Cancel", action: onCancel)
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                } else if model.cachedPartialBytes > 0 {
                    Button(action: onDownload) {
                        Label(
                            "Resume (\(model.cachedPartialBytes.formatted(.byteCount(style: .file))))",
                            systemImage: "arrow.clockwise.circle"
                        )
                    }
                    .buttonStyle(.bordered)
                    .tint(.orange)
                    .controlSize(.small)
                    .disabled(isAnyDownloadInProgress)
                } else {
                    Button(action: onDownload) {
                        Label("Download", systemImage: "arrow.down.circle")
                    }
                    .buttonStyle(.bordered)
                    .tint(LocalMLXTheme.accent)
                    .controlSize(.small)
                    .disabled(isAnyDownloadInProgress)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    metadataItems
                    Spacer(minLength: 0)
                    hubLinkView
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        metadataItems
                    }
                    hubLinkView
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)

            if isDownloading {
                downloadProgressView
            }
        }
        .padding(16)
        .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
        .contentShape(RoundedRectangle(cornerRadius: LocalMLXTheme.mediumCornerRadius, style: .continuous))
        .onTapGesture(perform: onSelectCard)
    }

    @ViewBuilder
    private var metadataItems: some View {
        if let size = model.estimatedSizeBytes, size > 0 {
            Label(size.formatted(.byteCount(style: .file)), systemImage: "internaldrive")
                .fontWeight(.medium)
                .foregroundStyle(.primary)
        } else if isHydratingMetadata {
            ProgressView()
                .controlSize(.mini)
        }

        if let requiredRAM = ModelCenterCatalogPolicy.estimatedRequiredRAMBytes(weightBytes: model.estimatedWeightBytes) {
            let formattedRAM = requiredRAM.formatted(.byteCount(style: .memory))
            Label("~\(formattedRAM) RAM", systemImage: "memorychip")
                .monospacedDigit()
        }

        let memoryFit = ModelCenterCatalogPolicy.memoryFit(
            weightBytes: model.estimatedWeightBytes,
            physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory
        )
        Label(
            localizedString(String.LocalizationValue(memoryFit.titleKey), locale: locale),
            systemImage: memoryFitSymbol(for: memoryFit)
        )
        .foregroundStyle(memoryFitColor(for: memoryFit))

        if let estimatedTPS = AppleSiliconHardwareProfile.estimatedDecodeTokensPerSecond(weightBytes: model.estimatedWeightBytes) {
            let formattedTPS = estimatedTPS.formatted(.number.precision(.fractionLength(0)).locale(locale))
            Label("~\(formattedTPS) tok/s", systemImage: "bolt")
                .help("Rough theoretical decode ceiling from unified memory bandwidth (\(AppleSiliconHardwareProfile.current.chipName)).")
        }

        if let contextTokens = ModelCenterCatalogPolicy.estimatedContextTokens(for: model) {
            let formattedContext = contextTokens.formatted(.number.notation(.compactName).locale(locale))
            Label("\(formattedContext) tok", systemImage: "arrow.left.and.right")
        }

        Label(
            localizedString(String.LocalizationValue(model.kind.titleKey), locale: locale),
            systemImage: model.kind == .vision ? "eye" : "text.alignleft"
        )

        if let downloads = model.downloads {
            let formattedDownloads = downloads.formatted(.number.notation(.compactName).locale(locale))
            Label(formattedDownloads, systemImage: "arrow.down")
        }
    }

    private func specBadge(_ text: String, tint: Color, wash: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold).monospacedDigit())
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(wash, in: Capsule())
    }

    @ViewBuilder
    private var hubLinkView: some View {
        if let url = model.hubURL {
            Link(destination: url) {
                Label("Hugging Face", systemImage: "arrow.up.right.square")
            }
        }
    }

    @ViewBuilder
    private var downloadProgressView: some View {
        if isFinalizingDownload {
            ProgressView("Installing Model")
                .controlSize(.small)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if let progress, let fraction = progress.fractionCompleted {
                    ProgressView(value: fraction)
                } else {
                    ProgressView("Downloading snapshot")
                        .controlSize(.small)
                }

                if let progress {
                    HStack(spacing: 10) {
                        Text("\(progress.completedBytes.formatted(.byteCount(style: .file))) of \(progress.totalBytes.formatted(.byteCount(style: .file)))")
                            .monospacedDigit()
                        Spacer(minLength: 0)
                        if let rate = progress.transferRateBytesPerSecond {
                            Text("\(Int64(rate).formatted(.byteCount(style: .file)))/s")
                                .monospacedDigit()
                        }
                        if let remaining = progress.estimatedRemainingTime {
                            Text("About \(Int((remaining / 60).rounded(.up))) min remaining")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    let inactiveDuration = progress.secondsSinceLastByteUpdate
                        ?? progress.secondsSinceTransferStarted
                    if inactiveDuration >= 60 {
                        Label(
                            progress.completedBytes == 0
                                ? "Waiting for the first data from the model host."
                                : "No new data has arrived for over a minute.",
                            systemImage: "clock"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func memoryFitSymbol(for fit: ModelMemoryFit) -> String {
        switch fit {
        case .likelyFits: "checkmark.circle"
        case .tight: "exclamationmark.circle"
        case .mayExceed: "xmark.circle"
        case .unknown: "questionmark.circle"
        }
    }

    private func memoryFitColor(for fit: ModelMemoryFit) -> Color {
        switch fit {
        case .likelyFits: .green
        case .tight: .orange
        case .mayExceed: .red
        case .unknown: .secondary
        }
    }
}

private struct ModelCatalogDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    let model: ModelCatalogEntry
    let installedModel: LocalModel?
    let isDownloading: Bool
    let isAnyDownloadInProgress: Bool
    let isFinalizingDownload: Bool
    let progress: ModelCenterDownloadProgress?
    let onDownload: () -> Void
    let onCancel: () -> Void
    let onUseInstalled: (LocalModel) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(model.title)
                            .font(.title2.weight(.bold))
                        Text(model.id)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        detailRow(
                            "Model type",
                            value: localizedString(String.LocalizationValue(model.kind.titleKey), locale: locale)
                        )
                        if let author = model.author {
                            detailRow("Author", value: author)
                        }
                        if let license = model.license {
                            detailRow("License", value: license)
                        }
                        if let quant = ModelCenterCatalogPolicy.quantizationLabel(for: model.id) {
                            detailRow("Quantization", value: quant)
                        }
                        if let paramCount = model.parameterCount {
                            detailRow("Parameters", value: ModelCenterCatalogPolicy.formattedParameterCount(paramCount))
                        }
                        if let size = model.estimatedSizeBytes, size > 0 {
                            detailRow("Download size", value: size.formatted(.byteCount(style: .file)))
                        }
                        if let weightBytes = model.estimatedWeightBytes, weightBytes > 0 {
                            detailRow("Weights size", value: weightBytes.formatted(.byteCount(style: .file)))
                        }
                        if let requiredRAM = ModelCenterCatalogPolicy.estimatedRequiredRAMBytes(weightBytes: model.estimatedWeightBytes) {
                            detailRow("Estimated RAM", value: "~\(requiredRAM.formatted(.byteCount(style: .memory)))")
                        }
                        if let estimatedTPS = AppleSiliconHardwareProfile.estimatedDecodeTokensPerSecond(weightBytes: model.estimatedWeightBytes) {
                            let formattedTPS = estimatedTPS.formatted(.number.precision(.fractionLength(0)).locale(locale))
                            detailRow("Theoretical speed", value: "~\(formattedTPS) tok/s (\(AppleSiliconHardwareProfile.current.chipName))")
                        }

                        if let contextTokens = ModelCenterCatalogPolicy.estimatedContextTokens(for: model) {
                            detailRow("Estimated context", value: "\(contextTokens.formatted()) tokens")
                        }
                        detailRow("Files selected", value: "\(model.downloadFiles.count)")
                        let memoryFit = ModelCenterCatalogPolicy.memoryFit(
                            weightBytes: model.estimatedWeightBytes,
                            physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory
                        )
                        detailRow(
                            "Estimated memory fit",
                            value: localizedString(String.LocalizationValue(memoryFit.titleKey), locale: locale)
                        )
                    }
                    .padding(16)
                    .localMLXSurface(cornerRadius: 14)

                    HStack(spacing: 12) {
                        if let installedModel {
                            Button {
                                onUseInstalled(installedModel)
                            } label: {
                                Label("Use in Chat", systemImage: "bubble.left.and.bubble.right")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(LocalMLXTheme.accent)
                            .controlSize(.large)
                        } else if isDownloading {
                            Button("Cancel", action: onCancel)
                                .buttonStyle(.bordered)
                                .controlSize(.large)
                        } else {
                            Button(action: onDownload) {
                                Label(
                                    model.cachedPartialBytes > 0
                                        ? "Resume (\(model.cachedPartialBytes.formatted(.byteCount(style: .file))))"
                                        : "Download",
                                    systemImage: model.cachedPartialBytes > 0 ? "arrow.clockwise.circle" : "arrow.down.circle"
                                )
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(LocalMLXTheme.accent)
                            .controlSize(.large)
                            .disabled(isAnyDownloadInProgress)
                        }

                        if let url = model.hubURL {
                            Link(destination: url) {
                                Label("View on Hugging Face", systemImage: "safari")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.large)
                        }
                    }

                    if isDownloading, let progress {
                        VStack(alignment: .leading, spacing: 6) {
                            if let fraction = progress.fractionCompleted {
                                ProgressView(value: fraction)
                            } else {
                                ProgressView()
                            }
                            Text("\(progress.completedBytes.formatted(.byteCount(style: .file))) / \(progress.totalBytes.formatted(.byteCount(style: .file)))")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(24)
            }
            .navigationTitle("Model Details")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 400)
        #endif
    }

    private func detailRow(_ label: LocalizedStringKey, value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .monospacedDigit()
        }
        .font(.subheadline)
    }
}
