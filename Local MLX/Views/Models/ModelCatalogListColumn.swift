import SwiftUI

/// The browsing side of Discover: search, quick filters, picks for this device, then results.
struct ModelCatalogListColumn: View {
    @Bindable var viewModel: ModelCenterViewModel
    @Binding var filters: ModelCatalogFilters
    let library: LocalModelLibrary
    let items: [ModelCatalogEntry]
    /// The row shown in the detail column, on wide layouts.
    let highlightedID: String?
    let showsBudgetGauge: Bool
    let showsUnfiltered: Bool
    let onSelect: (ModelCatalogEntry) -> Void
    /// A pick or a family was chosen: the detail should follow the new results.
    let onBrowse: () -> Void
    let onReset: () -> Void
    let onRetryDownload: () -> Void
    let onUseDownload: () -> Void

    private static let organizations = ["mlx-community", "lmstudio-community", "Qwen", "prism-ml"]

    private var isOverview: Bool {
        filters.showsOverview(
            searchText: viewModel.searchText,
            organization: viewModel.selectedOrganization,
            kind: viewModel.kind
        )
    }

    var body: some View {
        VStack(spacing: LocalMLXTheme.Spacing.sm) {
            filterBar
                .padding(.horizontal, LocalMLXTheme.Spacing.md)
                .padding(.top, LocalMLXTheme.Spacing.sm)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    statusNotices
                    browsingHeader
                    if isOverview {
                        overview
                            // Search is blocked while a model downloads: a pick would strand the list.
                            .disabled(viewModel.downloadingModelID != nil)
                    } else if let family = searchedFamily {
                        ModelFamilyHeader(family: family, installedCount: installedCount(of: family))
                            .padding(.bottom, LocalMLXTheme.Spacing.sm)
                    }
                    resultsHeader
                    results
                }
                .padding(.horizontal, LocalMLXTheme.Spacing.sm)
                .padding(.bottom, LocalMLXTheme.Spacing.md)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            #if os(iOS)
            .toolbarMinimizationBehavior(.onScrollDown, for: .navigationBar)
            #endif
        }
    }

    // MARK: - Search and filters

    private var filterBar: some View {
        ModelFilterBar(
            searchText: $viewModel.searchText,
            prompt: viewModel.kind == .vision ? "Search MLX vision models" : "Search MLX text models",
            isFiltering: filters.isFiltering || !viewModel.selectedOrganization.isEmpty,
            onSubmit: { viewModel.search() }
        ) {
            menuFilters
        }
        .disabled(viewModel.downloadingModelID != nil)
    }

    private var menuFilters: some View {
        Group {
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
            if filters.isFiltering || !viewModel.selectedOrganization.isEmpty {
                Divider()
                Button("Reset Filters", systemImage: "arrow.counterclockwise", action: onReset)
            }
        }
    }

    private var browsingHeader: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            ModelCatalogBudgetHeader(showsGauge: showsBudgetGauge)
            ModelCatalogFilterChips(filters: $filters, kind: $viewModel.kind)
                .disabled(viewModel.downloadingModelID != nil)
                .padding(.horizontal, LocalMLXTheme.Spacing.xs)
        }
        .padding(.vertical, LocalMLXTheme.Spacing.sm)
    }

    // MARK: - Overview

    @ViewBuilder
    private var overview: some View {
        DeviceRecommendationsSection(installedNames: Set(library.models.map(\.name))) { recommendation in
            viewModel.kind = recommendation.useCase.modelKind
            viewModel.searchText = recommendation.name
            onBrowse()
        }
        sectionHeader("Families")
        ModelFamilyPicker(families: ModelFamily.available(), installedCount: installedCount(of:)) { family in
            viewModel.searchText = family.query
            onBrowse()
        }
        .padding(.horizontal, LocalMLXTheme.Spacing.xs)
    }

    private var searchedFamily: ModelFamily? {
        ModelFamily.featured.first { $0.query.caseInsensitiveCompare(viewModel.searchText) == .orderedSame }
    }

    private func installedCount(of family: ModelFamily) -> Int {
        library.models.count { ModelFamily.matching(repositoryID: $0.name) == family }
    }

    private func sectionHeader(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(LocalMLXTheme.Typography.sectionLabel)
            .foregroundStyle(LocalMLXTheme.Ink.secondary)
            .padding(.horizontal, LocalMLXTheme.Spacing.xs)
            .padding(.top, LocalMLXTheme.Spacing.md)
            .padding(.bottom, LocalMLXTheme.Spacing.xs)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: - Results

    private var resultsHeader: some View {
        HStack(spacing: LocalMLXTheme.Spacing.sm) {
            if isOverview {
                sectionHeader("All Models")
            }
            Text("\(items.count) models")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .padding(.top, isOverview ? LocalMLXTheme.Spacing.sm : 0)
                .padding(.horizontal, LocalMLXTheme.Spacing.xs)
            if viewModel.isHydratingSizes {
                ProgressView()
                    .controlSize(.mini)
                    .accessibilityLabel("Checking sizes…")
            }
            Spacer()
        }
    }

    @ViewBuilder
    private var results: some View {
        if items.isEmpty, viewModel.isSearching || viewModel.isLoadingMore {
            ModelPlaceholderRows(accessibilityTitle: "Searching Hugging Face…")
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
                Button("Reset Filters", action: onReset)
            }
        } else {
            resultRows
        }
    }

    @ViewBuilder
    private var resultRows: some View {
        let installedNames = Set(library.models.map(\.name))
        ForEach(items) { model in
            ModelCatalogRow(
                model: model,
                isInstalled: installedNames.contains(model.id),
                isDownloading: viewModel.downloadingModelID == model.id,
                isSelected: highlightedID == model.id
            ) {
                onSelect(model)
            }
        }

        if !showsUnfiltered {
            Text("Uncensored models are hidden. You can show them in Settings, under Privacy & About.")
                .font(.caption)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, LocalMLXTheme.Spacing.xs)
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
            .padding(.vertical, LocalMLXTheme.Spacing.md)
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
                onAction: viewModel.canRetryDownload ? onRetryDownload : nil,
                onDismiss: { viewModel.dismissDownloadError() }
            )
        } else if let message = viewModel.downloadMessage {
            let canUse = viewModel.completedModel(in: library) != nil
            LocalMLXInlineNotice(
                tone: viewModel.wasLastDownloadCancelled ? .info : .success,
                title: viewModel.wasLastDownloadCancelled ? "Download Cancelled" : "Download Complete",
                message: message,
                actionTitle: canUse ? "Use in Chat" : nil,
                onAction: canUse ? onUseDownload : nil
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
}
