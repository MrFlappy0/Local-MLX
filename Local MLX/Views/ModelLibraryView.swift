import SwiftUI
import UniformTypeIdentifiers

private enum LibraryKindFilter: String, CaseIterable, Identifiable {
    case all
    case text
    case vision

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .all: "All"
        case .text: "Text"
        case .vision: "Vision"
        }
    }

    func matches(_ model: LocalModel) -> Bool {
        switch self {
        case .all: true
        case .text: model.kind == .text
        case .vision: model.kind == .vision
        }
    }
}

struct ModelLibraryView: View {
    let library: LocalModelLibrary
    let loadedModelID: UUID?
    let isModelBusy: Bool
    let onUnloadSelectedModel: @MainActor @Sendable () async -> Bool
    let onOpenDiscover: (() -> Void)?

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

    private var filteredModels: [LocalModel] {
        let needle = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return library.models.filter { model in
            guard kindFilter.matches(model) else { return false }
            guard !needle.isEmpty else { return true }
            return model.name.localizedCaseInsensitiveContains(needle)
        }
    }

    private var hasActiveFilter: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || kindFilter != .all
    }

    var body: some View {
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
                            Label("Browse Hugging Face", systemImage: "globe")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LocalMLXTheme.accent)
                        .controlSize(.small)
                        .disabled(library.isLoading || library.isImporting || library.isUninstallingModel)

                        Button {
                            isSetupGuidePresented = true
                        } label: {
                            Label("Help Me Choose", systemImage: "wand.and.stars")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(library.isLoading || library.isImporting || library.isUninstallingModel)

                        Button {
                            isImporterPresented = true
                        } label: {
                            Label("Import Folder…", systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(library.isLoading || library.isImporting || library.isUninstallingModel)
                    }
                }

                filterControls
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
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if library.models.isEmpty {
                emptyModelsState
            } else if filteredModels.isEmpty {
                ContentUnavailableView {
                    Label("No Matching Models", systemImage: "magnifyingglass")
                } description: {
                    Text("No installed models match your current filter.")
                } actions: {
                    Button("Reset Filters") {
                        searchText = ""
                        kindFilter = .all
                    }
                    .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                modelList
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .frame(maxWidth: LocalMLXTheme.wideContentWidth, maxHeight: .infinity, alignment: .topLeading)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LocalMLXTheme.canvasBackground)
        .navigationTitle("Models")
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

    private var filterControls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: LocalMLXTheme.Spacing.md) {
                searchField
                kindFilterChips
            }

            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
                searchField
                kindFilterChips
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Filter installed models…", text: $searchText)
                .textFieldStyle(.plain)
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear Search")
            }
        }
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

    private var kindFilterChips: some View {
        LocalMLXFlowLayout(spacing: 8, lineSpacing: 6) {
            ForEach(LibraryKindFilter.allCases) { option in
                LocalMLXFilterChip(
                    title: option.title,
                    isSelected: kindFilter == option
                ) {
                    kindFilter = option
                }
            }
            if hasActiveFilter {
                Button("Reset") {
                    searchText = ""
                    kindFilter = .all
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }
        }
    }

    private var modelList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(filteredModels) { model in
                    LocalModelRow(
                        model: model,
                        library: library,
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
        .scrollIndicators(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .top)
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

    private var setupGuideButton: some View {
        Button {
            isSetupGuidePresented = true
        } label: {
            Label("Help Me Choose", systemImage: "wand.and.stars")
        }
        .buttonStyle(.bordered)
        .disabled(library.isLoading || library.isImporting || library.isUninstallingModel)
    }

    private var emptyModelsState: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: library.errorMessage == nil ? "cpu.fill" : "exclamationmark.triangle")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(library.errorMessage == nil ? LocalMLXTheme.accent : LocalMLXTheme.warningTint)
                    .frame(width: 56, height: 56)
                    .background(
                        library.errorMessage == nil ? LocalMLXTheme.accentWash : LocalMLXTheme.warningTint.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: LocalMLXTheme.mediumCornerRadius, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: LocalMLXTheme.mediumCornerRadius, style: .continuous)
                            .strokeBorder(
                                library.errorMessage == nil ? LocalMLXTheme.accentOutline : LocalMLXTheme.warningTint.opacity(0.25),
                                lineWidth: 1
                            )
                    }
                    .accessibilityHidden(true)

                VStack(spacing: 8) {
                    Text(library.errorMessage == nil ? "No Models Installed" : "Model Library Needs Attention")
                        .font(.title2.weight(.bold))
                        .multilineTextAlignment(.center)

                    if let errorMessage = library.errorMessage {
                        LocalMLXInlineNotice(
                            tone: .warning,
                            message: errorMessage,
                            onDismiss: { library.clearError() }
                        )
                    } else {
                        Text("Choose a compatible model to begin. Import a model folder from this device or browse Hugging Face.")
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
            Label("Import Folder…", systemImage: "square.and.arrow.down")
        }
        .buttonStyle(.bordered)
        .disabled(library.isLoading || library.isImporting || library.isUninstallingModel)
    }

    private var browseButton: some View {
        Button(action: openCatalog) {
            Label("Browse Hugging Face", systemImage: "globe")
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
    let onUnload: () -> Void
    let onUninstall: () -> Void

    @State private var storageDetails: LocalModelStorageDetails?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 14) {
                modelIcon
                modelDetails
                Spacer(minLength: 10)
                rowControls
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
                    selectionButtons
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.hairline
                .frame(height: 1)
        }
        .task(id: model.id) {
            storageDetails = await library.storageDetails(for: model)
        }
    }

    private var modelIcon: some View {
        Image(systemName: isLoaded ? "bolt.circle.fill" : (isSelected ? "checkmark" : (model.kind == .vision ? "eye.fill" : "cpu.fill")))
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(isLoaded ? LocalMLXTheme.successTint : LocalMLXTheme.accent)
            .frame(width: 42, height: 42)
            .background(
                (isLoaded ? LocalMLXTheme.successTint.opacity(0.12) : LocalMLXTheme.accentWash),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
    }

    private var modelDetails: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.name)
                .font(.headline)
                .lineLimit(2)
                .truncationMode(.middle)

            LocalMLXFlowLayout(spacing: 8, lineSpacing: 4) {
                LocalMLXStatusPill(
                    title: model.kind == .vision ? "Vision Model" : "Text Model",
                    symbol: model.kind == .vision ? "eye" : "text.alignleft"
                )
                Text("Imported \(model.importedAt, format: .dateTime.month(.abbreviated).day().year())")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            LocalMLXFlowLayout(spacing: 12, lineSpacing: 4) {
                if let byteCount = storageDetails?.byteCount, byteCount > 0 {
                    Label("Local copy: \(byteCount.formatted(.byteCount(style: .file)))", systemImage: "internaldrive")
                        .help("Size of the installed Local MLX copy. The shared Hugging Face cache is not included.")
                }
                if let quantizationBits = storageDetails?.quantizationBits {
                    Label("\(quantizationBits)-bit weights", systemImage: "square.stack.3d.up")
                }
                if let maximumContextTokens = storageDetails?.maximumContextTokens {
                    Label("Configured context: \(maximumContextTokens.formatted()) tokens", systemImage: "arrow.left.and.right")
                }
                if let architecture = storageDetails?.architecture {
                    Label(architecture, systemImage: "cpu")
                        .help("Architecture reported by config.json")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var rowControls: some View {
        HStack(spacing: 8) {
            selectionButtons
            optionsMenu
        }
    }

    @ViewBuilder
    private var selectionButtons: some View {
        if isLoaded {
            HStack(spacing: 8) {
                LocalMLXStatusPill(
                    title: "Loaded",
                    symbol: "checkmark.circle.fill",
                    tint: LocalMLXTheme.successTint
                )
                Button("Unload", action: onUnload)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(isModelBusy || isOperationInProgress)
            }
        } else if isSelected {
            LocalMLXStatusPill(
                title: "Selected",
                symbol: "checkmark.circle.fill"
            )
        } else {
            Button(action: onSelect) {
                Label("Use", systemImage: "bubble.left")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(isModelBusy || isOperationInProgress)
        }
    }

    private var optionsMenu: some View {
        Menu {
            if !isSelected {
                Button("Use for Chat", systemImage: "bubble.left", action: onSelect)
                    .disabled(isModelBusy || isOperationInProgress)
            }
            if isLoaded {
                Button("Unload Model", systemImage: "eject", action: onUnload)
                    .disabled(isModelBusy || isOperationInProgress)
            }
            Button(role: .destructive, action: onUninstall) {
                Label("Delete Model", systemImage: "trash")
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
