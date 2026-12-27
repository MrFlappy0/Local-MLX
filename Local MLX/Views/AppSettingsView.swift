import SwiftUI

struct AppSettingsView: View {
    let coordinator: AppCoordinator?
    /// Set when the surrounding shell already lists the categories: only that page is shown.
    let externalCategory: SettingsCategory?
    let onOpenModels: () -> Void
    let onOpenHistory: () -> Void
    let onOpenGeneration: () -> Void
    let onOpenLocalAPI: () -> Void
    let benchmarkHistoryStore: BenchmarkHistoryStore
    let runtimeMonitor: PlatformRuntimeMonitor

    init(
        coordinator: AppCoordinator? = nil,
        externalCategory: SettingsCategory? = nil,
        onOpenModels: @escaping () -> Void,
        onOpenHistory: @escaping () -> Void,
        onOpenGeneration: @escaping () -> Void,
        onOpenLocalAPI: @escaping () -> Void,
        benchmarkHistoryStore: BenchmarkHistoryStore = .shared,
        runtimeMonitor: PlatformRuntimeMonitor = .shared
    ) {
        self.coordinator = coordinator
        self.externalCategory = externalCategory
        self.onOpenModels = onOpenModels
        self.onOpenHistory = onOpenHistory
        self.onOpenGeneration = onOpenGeneration
        self.onOpenLocalAPI = onOpenLocalAPI
        self.benchmarkHistoryStore = benchmarkHistoryStore
        self.runtimeMonitor = runtimeMonitor
    }

    @Environment(\.locale) private var locale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var localCategory: SettingsCategory = .general
    @State private var settingsSearch = ""
    @State private var huggingFaceCacheBytes: Int64?
    @State private var huggingFaceCachePath: String?
    @State private var isClearingHFCache = false
    @State private var isClearHFCacheConfirmationPresented = false
    @State private var cacheNoticeTone: LocalMLXNoticeTone = .info
    @State private var cacheNotice: String?
    @State private var benchmarkHistory: [BenchmarkHistoryEntry] = []
    @State private var benchmarkHistoryError: String?
    @State private var isPerformanceDashboardPresented = false

    private let hardwareProfile = AppleSiliconHardwareProfile.current

    private var selectedCategory: SettingsCategory {
        externalCategory ?? localCategory
    }

    private var filteredCategories: [SettingsCategory] {
        let query = settingsSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return SettingsCategory.allCases }
        return SettingsCategory.allCases.filter { category in
            category.localizedTitle(locale: locale).localizedStandardContains(query)
                || category.searchTerms.localizedStandardContains(query)
        }
    }

    var body: some View {
        Group {
            if let externalCategory {
                settingsDetailView
                    .id(externalCategory)
                    .readableScrollWidth()
                    .navigationTitle(externalCategory.localizedTitle(locale: locale))
            } else {
                standaloneLayout
                    .localizedNavigationTitle("Settings")
            }
        }
        .scrollContentBackground(.hidden)
        .background(LocalMLXTheme.canvasBackground)
        .tint(LocalMLXTheme.accent)
        .onChange(of: settingsSearch) { _, _ in
            if let firstMatch = filteredCategories.first, !filteredCategories.contains(selectedCategory) {
                localCategory = firstMatch
            }
        }
        .task {
            await refreshHuggingFaceCacheInfo()
            benchmarkHistory = await benchmarkHistoryStore.load()
            await coordinator?.sync.refreshAvailability()
        }
        .sheet(isPresented: $isPerformanceDashboardPresented) {
            SettingsPerformanceDashboard(
                coordinator: coordinator,
                benchmarkHistoryStore: benchmarkHistoryStore,
                hardwareProfile: hardwareProfile,
                runtimeMonitor: runtimeMonitor,
                benchmarkHistory: $benchmarkHistory
            )
        }
        .confirmationDialog(
            "Clear Hugging Face download cache?",
            isPresented: $isClearHFCacheConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("Clear Cache", role: .destructive) {
                Task { await clearHuggingFaceCache() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Removes cached Hugging Face download files only. Your installed models in Local MLX remain untouched.")
        }
    }

    @ViewBuilder
    private var standaloneLayout: some View {
        #if os(iOS)
        if horizontalSizeClass == .compact {
            compactCategoryLayout
        } else {
            sidebarLayout
        }
        #else
        sidebarLayout
        #endif
    }

    private var sidebarLayout: some View {
        HStack(spacing: 0) {
            SettingsSidebar(
                searchText: $settingsSearch,
                categories: filteredCategories,
                selectedCategory: selectedCategory,
                onSelect: { localCategory = $0 }
            )
            .frame(minWidth: 200, idealWidth: 224, maxWidth: 280)

            Divider()

            settingsDetailView
                .id(selectedCategory)
                .readableScrollWidth()
                .settingsHubBar(.category(selectedCategory), categories: filteredCategories) { destination in
                    if case .category(let category) = destination { localCategory = category }
                }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var compactCategoryLayout: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                TextField("Search settings", text: $settingsSearch)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .localMLXGlass(in: Capsule(), interactive: true)

                if !filteredCategories.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(filteredCategories) { category in
                                LocalMLXFilterChip(
                                    title: category.title,
                                    symbol: category.symbol,
                                    isSelected: selectedCategory == category
                                ) {
                                    localCategory = category
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            Divider()

            if filteredCategories.isEmpty {
                ContentUnavailableView.search(text: settingsSearch)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                settingsDetailView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder
    private var settingsDetailView: some View {
        switch selectedCategory {
        case .general:
            GeneralSettingsPage(
                coordinator: coordinator,
                onOpenModels: onOpenModels,
                onOpenHistory: onOpenHistory,
                onOpenGeneration: onOpenGeneration,
                onOpenLocalAPI: onOpenLocalAPI
            )
        case .appearance:
            AppearanceSettingsPage()
        case .chatAndGeneration:
            ChatGenerationSettingsPage(coordinator: coordinator, onOpenGeneration: onOpenGeneration)
        case .performance:
            PerformanceSettingsPage(
                coordinator: coordinator,
                benchmarkHistoryStore: benchmarkHistoryStore,
                hardwareProfile: hardwareProfile,
                benchmarkHistory: $benchmarkHistory,
                benchmarkHistoryError: $benchmarkHistoryError,
                isPerformanceDashboardPresented: $isPerformanceDashboardPresented
            )
        case .storage:
            StorageSettingsPage(
                huggingFaceCacheBytes: huggingFaceCacheBytes,
                huggingFaceCachePath: huggingFaceCachePath,
                isClearingHFCache: isClearingHFCache,
                cacheNoticeTone: cacheNoticeTone,
                cacheNotice: $cacheNotice,
                isClearHFCacheConfirmationPresented: $isClearHFCacheConfirmationPresented,
                onOpenHistory: onOpenHistory
            )
        case .modelDefaults:
            ModelDefaultsSettingsPage(coordinator: coordinator)
        case .iCloud:
            ICloudSettingsPage(coordinator: coordinator, onOpenHistory: onOpenHistory)
        case .skills:
            SkillsSettingsPage(coordinator: coordinator)
        case .voice:
            VoiceSettingsPage()
        case .memory:
            MemorySettingsPage(coordinator: coordinator)
        case .webSearch:
            WebSearchSettingsPage()
        case .mcp:
            MCPSettingsPage(coordinator: coordinator)
        case .localAPI:
            LocalAPISettingsPage(coordinator: coordinator, onOpenLocalAPI: onOpenLocalAPI)
        case .privacy:
            PrivacySettingsPage()
        }
    }

    private func refreshHuggingFaceCacheInfo() async {
        let service = ModelCenterService()
        let path = await service.huggingFaceCacheDirectory()?.path
        let size = await service.huggingFaceCacheSizeBytes()
        huggingFaceCachePath = path
        huggingFaceCacheBytes = size
    }

    private func clearHuggingFaceCache() async {
        isClearingHFCache = true
        defer { isClearingHFCache = false }
        let service = ModelCenterService()
        do {
            try await service.clearHuggingFaceCache()
            await refreshHuggingFaceCacheInfo()
            cacheNoticeTone = .success
            cacheNotice = localizedString("Hugging Face download cache cleared.", locale: locale)
        } catch {
            cacheNoticeTone = .error
            cacheNotice = error.localizedDescription
        }
    }
}

#Preview("Settings Page") {
    NavigationStack {
        AppSettingsView(
            externalCategory: .general,
            onOpenModels: {},
            onOpenHistory: {},
            onOpenGeneration: {},
            onOpenLocalAPI: {}
        )
    }
    #if os(macOS)
    .frame(width: 900, height: 640)
    #endif
}

#Preview("Settings") {
    NavigationStack {
        AppSettingsView(
            coordinator: nil,
            onOpenModels: {},
            onOpenHistory: {},
            onOpenGeneration: {},
            onOpenLocalAPI: {}
        )
    }
    #if os(macOS)
    .frame(width: 820, height: 640)
    #endif
}
