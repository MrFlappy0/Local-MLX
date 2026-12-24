import SwiftUI

enum SettingsCategory: String, CaseIterable, Hashable, Identifiable {
    case general
    case appearance
    case chatAndGeneration
    case performance
    case storage
    case iCloud
    case skills
    case mcp
    case localAPI
    case privacy

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .general: "General"
        case .appearance: "Appearance"
        case .chatAndGeneration: "Chat & Generation"
        case .performance: "Performance"
        case .storage: "Models & Storage"
        case .iCloud: "iCloud Sync"
        case .skills: "Skills"
        case .mcp: "MCP & Integrations"
        case .localAPI: "Local API"
        case .privacy: "Privacy & About"
        }
    }

    func localizedTitle(locale: Locale) -> String {
        switch self {
        case .general: localizedString("General", locale: locale)
        case .appearance: localizedString("Appearance", locale: locale)
        case .chatAndGeneration: localizedString("Chat & Generation", locale: locale)
        case .performance: localizedString("Performance", locale: locale)
        case .storage: localizedString("Models & Storage", locale: locale)
        case .iCloud: localizedString("iCloud Sync", locale: locale)
        case .skills: localizedString("Skills", locale: locale)
        case .mcp: localizedString("MCP & Integrations", locale: locale)
        case .localAPI: localizedString("Local API", locale: locale)
        case .privacy: localizedString("Privacy & About", locale: locale)
        }
    }

    var searchTerms: String {
        switch self {
        case .general: "general menu bar intro history général barre menus historique"
        case .appearance: "appearance theme light dark system language region apparence thème clair sombre langue"
        case .chatAndGeneration: "chat generation sampling temperature top-p thinking seed context json stop génération échantillonnage température réflexion graine contexte"
        case .performance: "performance mlx hardware memory unload benchmark profile gpu bandwidth matériel mémoire décharger profil bande passante"
        case .storage: "models storage hugging face cache clear download folder modèles stockage cache téléchargement dossier"
        case .iCloud: "icloud sync drive backup conversations container conflict tombstones synchronisation sauvegarde conteneur conflits"
        case .skills: "skills import markdown zip instructions safety permissions compétences importer sécurité autorisations"
        case .mcp: "mcp tools integrations filesystem git sqlite localhost stdio outils intégrations système fichiers local"
        case .localAPI: "local api server loopback token openai keychain serveur local jeton trousseau"
        case .privacy: "privacy security shortcuts about license github confidentialité sécurité raccourcis à propos licence"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintbrush"
        case .chatAndGeneration: "slider.horizontal.3"
        case .performance: "gauge.with.dots.needle.67percent"
        case .storage: "internaldrive"
        case .iCloud: "icloud"
        case .skills: "sparkles.rectangle.stack"
        case .mcp: "wrench.and.screwdriver"
        case .localAPI: "network"
        case .privacy: "lock.shield"
        }
    }
}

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
    @AppStorage("localMLX.appearance") private var appearance = "system"
    @AppStorage("localMLX.interfaceLanguage") private var interfaceLanguage = "en"
    @AppStorage(LocalMLXPreferenceKeys.autoUnloadIntervalSeconds) private var autoUnloadIntervalSeconds = 1_800
    @AppStorage("localMLX.iCloudSyncEnabled") private var iCloudSyncEnabled = false
    @AppStorage("localMLX.showMenuBarExtra") private var showMenuBarExtra = true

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
                    .frame(maxWidth: LocalMLXTheme.contentWidth)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .navigationTitle(externalCategory.title)
            } else {
                standaloneLayout
                    .navigationTitle("Settings")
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
            await coordinator?.refreshICloudAvailability()
        }
        .sheet(isPresented: $isPerformanceDashboardPresented) {
            if let coordinator {
                let isBusy = coordinator.chatViewModel.isGenerating
                    || coordinator.chatViewModel.isLoadingModel
                    || coordinator.chatViewModel.isServingExternalRequest
                PerformanceDashboardSheet(
                    benchmarkHistoryStore: benchmarkHistoryStore,
                    throughputSamples: coordinator.chatViewModel.liveThroughputSamples,
                    currentTokensPerSecond: coordinator.chatViewModel.liveTokensPerSecond,
                    contextTokenCount: coordinator.chatViewModel.contextTokenCount,
                    maxContextTokens: coordinator.generationSettings.settings.effectiveMaxKVSize ?? 32_768,
                    memorySnapshot: coordinator.chatViewModel.gpuMemorySnapshot,
                    hardwareProfile: hardwareProfile,
                    performanceProfile: coordinator.generationSettings.settings.performanceProfile,
                    lastMetrics: coordinator.chatViewModel.messages.last(where: { $0.role == .assistant })?.generationMetrics,
                    loadDuration: coordinator.chatViewModel.lastModelLoadDuration,
                    thermalState: runtimeMonitor.thermalState,
                    canRunBenchmark: coordinator.chatViewModel.loadedModelID != nil && !isBusy,
                    isBenchmarking: coordinator.chatViewModel.isBenchmarking,
                    benchmarkProgressText: coordinator.chatViewModel.benchmarkProgressText,
                    onRunBenchmark: {
                        _ = await coordinator.chatViewModel.runModelBenchmark(
                            settings: coordinator.generationSettings.settings
                        )
                        benchmarkHistory = await benchmarkHistoryStore.load()
                    },
                    onRunProfileSuite: {
                        _ = await coordinator.chatViewModel.runReproducibleBenchmarkSuite(
                            settings: coordinator.generationSettings.settings
                        )
                        benchmarkHistory = await benchmarkHistoryStore.load()
                    }
                )
            } else {
                PerformanceDashboardSheet(
                    benchmarkHistoryStore: benchmarkHistoryStore,
                    throughputSamples: [],
                    currentTokensPerSecond: nil,
                    contextTokenCount: nil,
                    maxContextTokens: 32_768,
                    memorySnapshot: nil,
                    hardwareProfile: hardwareProfile,
                    performanceProfile: .platformDefault,
                    lastMetrics: nil,
                    loadDuration: nil,
                    thermalState: runtimeMonitor.thermalState,
                    canRunBenchmark: false,
                    isBenchmarking: false,
                    onRunBenchmark: nil
                )
            }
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
            settingsSidebar
                .frame(minWidth: 200, idealWidth: 224, maxWidth: 280)

            Divider()

            settingsDetailView
                .id(selectedCategory)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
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

    private var settingsSidebar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Search settings", text: $settingsSearch)
                    .textFieldStyle(.plain)
                if !settingsSearch.isEmpty {
                    Button {
                        settingsSearch = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .localMLXSurface(cornerRadius: LocalMLXTheme.compactCornerRadius)
            .padding(.horizontal, 12)
            .padding(.top, 12)

            if filteredCategories.isEmpty {
                ContentUnavailableView.search(text: settingsSearch)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(filteredCategories) { category in
                            let isSelected = selectedCategory == category
                            Button {
                                localCategory = category
                            } label: {
                                Label(category.title, systemImage: category.symbol)
                                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                    .foregroundStyle(isSelected ? LocalMLXTheme.accent : .primary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.small, style: .continuous)
                                            .fill(isSelected ? LocalMLXTheme.accentWash : Color.clear)
                                    )
                                    .contentShape(RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.small, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 12)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(LocalMLXTheme.surface)
    }

    @ViewBuilder
    private var settingsDetailView: some View {
        switch selectedCategory {
        case .general:
            generalForm
        case .appearance:
            appearanceForm
        case .chatAndGeneration:
            if let coordinator {
                GenerationSettingsView(store: coordinator.generationSettings, isEmbeddedInSettings: true)
            } else {
                Form {
                    Section("Generation") {
                        Button("Open Generation Settings…", action: onOpenGeneration)
                    }
                }
                .formStyle(.grouped)
            }
        case .performance:
            performanceForm
        case .storage:
            storageForm
        case .iCloud:
            iCloudForm
        case .skills:
            SkillsCenterView(
                chatViewModel: coordinator?.chatViewModel,
                isEmbeddedInSettings: true
            )
        case .mcp:
            MCPIntegrationsView(
                selectedModelName: coordinator?.modelLibrary.selectedModel?.name,
                isEmbeddedInSettings: true,
                onRefreshChatTools: {
                    await coordinator?.chatViewModel.refreshMCPTools()
                }
            )
        case .localAPI:
            if let coordinator {
                LocalAPIServerSettingsView(server: coordinator.localAPIServer, isEmbeddedInSettings: true)
            } else {
                Form {
                    Section("Local API") {
                        Button("Open Local API Settings…", action: onOpenLocalAPI)
                    }
                }
                .formStyle(.grouped)
            }
        case .privacy:
            privacyAndAboutForm
        }
    }

    private var generalForm: some View {
        Form {
            #if DEBUG
            Section {
                DebugPerformanceBanner()
            }
            #endif

            #if os(macOS)
            Section {
                Toggle("Show Local MLX in menu bar", isOn: $showMenuBarExtra)
            } header: {
                Text("Menu Bar")
            } footer: {
                Text("Displays GPU memory, decode speed, and quick prompt entry from the macOS menu bar.")
            }
            #endif

            Section("Workspaces & Shortcuts") {
                Button(action: onOpenModels) {
                    Label("Manage Installed Models…", systemImage: "square.stack.3d.up")
                }
                Button(action: onOpenHistory) {
                    Label("Conversation History & Backups…", systemImage: "clock.arrow.circlepath")
                }
                Button(action: onOpenGeneration) {
                    Label("Generation Defaults…", systemImage: "slider.horizontal.3")
                }
                Button(action: onOpenLocalAPI) {
                    Label("Loopback Local API…", systemImage: "network")
                }
                if let coordinator {
                    Button {
                        coordinator.isFirstLaunchPresentationPresented = true
                    } label: {
                        Label("Open Introduction Guide", systemImage: "questionmark.circle")
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var appearanceForm: some View {
        Form {
            Section("Appearance & Language") {
                Picker("Appearance", selection: $appearance) {
                    Text("System").tag("system")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }
                .pickerStyle(.segmented)

                Picker("Interface language", selection: $interfaceLanguage) {
                    Text("English").tag("en")
                    Text("Français").tag("fr")
                    Text("System language").tag("system")
                }
            }
        }
        .formStyle(.grouped)
    }

    private var performanceForm: some View {
        Form {
            if let benchmarkHistoryError {
                Section {
                    LocalMLXInlineNotice(
                        tone: .warning,
                        message: benchmarkHistoryError,
                        onDismiss: { self.benchmarkHistoryError = nil }
                    )
                }
            }

            Section("Apple Silicon Hardware") {
                LabeledContent("Chip", value: hardwareProfile.chipName)
                LabeledContent(
                    "Unified Memory",
                    value: ByteCountFormatter.string(fromByteCount: Int64(hardwareProfile.physicalMemoryBytes), countStyle: .memory)
                )
                LabeledContent("Estimated Bandwidth", value: "\(Int(hardwareProfile.memoryBandwidthGBPerSecond)) GB/s")
                if let workingSet = hardwareProfile.recommendedMaxWorkingSetBytes {
                    LabeledContent(
                        "Metal Working Set",
                        value: ByteCountFormatter.string(fromByteCount: Int64(workingSet), countStyle: .memory)
                    )
                }
                if let cores = hardwareProfile.performanceCoreCount {
                    LabeledContent("Performance Cores", value: "\(cores)")
                }
            }

            Section {
                if let coordinator {
                    let profileBinding = Binding<MLXPerformanceProfile>(
                        get: { coordinator.generationSettings.settings.performanceProfile },
                        set: { newProfile in
                            var updated = coordinator.generationSettings.settings
                            updated.performanceProfile = newProfile
                            coordinator.generationSettings.update(updated)
                        }
                    )
                    Picker("Performance Profile", selection: profileBinding) {
                        ForEach(MLXPerformanceProfile.allCases) { profile in
                            Text(LocalizedStringKey(profile.displayTitle)).tag(profile)
                        }
                    }
                }

                Picker("Unload model after inactivity", selection: $autoUnloadIntervalSeconds) {
                    Text("Never").tag(0)
                    Text("5 minutes").tag(300)
                    Text("15 minutes").tag(900)
                    Text("30 minutes").tag(1_800)
                    Text("60 minutes").tag(3_600)
                }
            } header: {
                Text("MLX Execution Policy")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    if let summary = coordinator?.generationSettings.settings.performanceProfile.summaryDescription {
                        Text(summary)
                    }
                    Text("Releases GPU memory when idle without removing downloaded files. Browsing conversations never forces a model reload.")
                }
            }

            Section("Telemetry & Benchmarks") {
                Button {
                    isPerformanceDashboardPresented = true
                } label: {
                    Label("Open Performance Dashboard…", systemImage: "chart.xyaxis.line")
                }

                if let coordinator {
                    Button(coordinator.chatViewModel.isBenchmarking ? "Running Benchmark…" : "Run Quick Benchmark") {
                        Task {
                            _ = await coordinator.chatViewModel.runModelBenchmark(
                                settings: coordinator.generationSettings.settings
                            )
                            benchmarkHistory = await benchmarkHistoryStore.load()
                        }
                    }
                    .disabled(coordinator.chatViewModel.loadedModelID == nil || coordinator.chatViewModel.isBusy)

                    if coordinator.chatViewModel.loadedModelID == nil {
                        Text("Load a model in Chat to run a deterministic benchmark.")
                            .font(LocalMLXTheme.Typography.metadata)
                            .foregroundStyle(.secondary)
                    }

                    if let result = coordinator.chatViewModel.lastBenchmarkResult {
                        LabeledContent(result.modelName) {
                            HStack(spacing: 10) {
                                if let tps = result.generationTokensPerSecond {
                                    Text("\(tps, format: .number.precision(.fractionLength(1))) tok/s")
                                }
                                if let ttft = result.timeToFirstToken {
                                    Text("TTFT \(ttft, format: .number.precision(.fractionLength(2))) s")
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .font(.caption.monospacedDigit())
                        }
                    }
                }

                if !benchmarkHistory.isEmpty {
                    DisclosureGroup("Recent Benchmark History (\(benchmarkHistory.count))") {
                        ForEach(benchmarkHistory.prefix(5)) { entry in
                            LabeledContent(entry.modelName) {
                                if let tps = entry.generationTokensPerSecond {
                                    Text("\(tps, format: .number.precision(.fractionLength(1))) tok/s")
                                        .font(.caption.monospacedDigit())
                                }
                            }
                        }
                        Button("Clear Benchmark History", role: .destructive) {
                            Task {
                                do {
                                    try await benchmarkHistoryStore.clear()
                                    benchmarkHistory = []
                                } catch {
                                    benchmarkHistoryError = localizedString(
                                        "Could not clear benchmark history: \(error.localizedDescription)",
                                        locale: locale
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var storageForm: some View {
        Form {
            Section("Local Libraries") {
                Button("Manage Installed Models…", action: onOpenModels)
                Button("Manage History & Backups…", action: onOpenHistory)
            }

            Section("Hugging Face Download Cache") {
                LabeledContent("Cached Download Data") {
                    if let bytes = huggingFaceCacheBytes {
                        Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                            .monospacedDigit()
                    } else {
                        Text("Calculating…")
                            .foregroundStyle(.secondary)
                    }
                }
                if let path = huggingFaceCachePath {
                    LabeledContent("Location", value: path)
                }
                Button("Clear Download Cache…", role: .destructive) {
                    isClearHFCacheConfirmationPresented = true
                }
                .disabled(isClearingHFCache || (huggingFaceCacheBytes ?? 0) == 0)

                if let cacheNotice {
                    LocalMLXInlineNotice(
                        tone: cacheNoticeTone,
                        message: cacheNotice,
                        onDismiss: { self.cacheNotice = nil }
                    )
                }
            }
        }
        .formStyle(.grouped)
    }

    private var iCloudForm: some View {
        Form {
            Section("iCloud Conversation Sync") {
                Toggle("Sync conversations with iCloud Drive", isOn: $iCloudSyncEnabled)
                    .onChange(of: iCloudSyncEnabled) { _, enabled in
                        if enabled, let coordinator {
                            Task { await coordinator.syncICloudNow() }
                        }
                    }

                if let coordinator {
                    LabeledContent("Container Status") {
                        if coordinator.isSyncingICloud {
                            ProgressView().controlSize(.small)
                        } else {
                            switch coordinator.iCloudAvailability {
                            case .available:
                                LocalMLXStatusPill(
                                    title: "Connected",
                                    symbol: "icloud.and.arrow.up",
                                    tint: LocalMLXTheme.successTint
                                )
                            case .signedOut:
                                LocalMLXStatusPill(
                                    title: "Signed Out",
                                    symbol: "icloud.slash",
                                    tint: LocalMLXTheme.warningTint
                                )
                            case .containerUnavailable:
                                LocalMLXStatusPill(
                                    title: "Unavailable",
                                    symbol: "icloud.slash",
                                    tint: LocalMLXTheme.warningTint
                                )
                            }
                        }
                    }

                    LabeledContent("Container ID") {
                        Text(iCloudConversationSyncService.containerIdentifier)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }

                    if let lastSync = coordinator.lastICloudSyncDate {
                        LabeledContent("Last Sync") {
                            Text(lastSync, format: .dateTime.month(.abbreviated).day().hour().minute())
                                .font(LocalMLXTheme.Typography.metadata)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let message = coordinator.lastICloudSyncMessage {
                        LabeledContent("Last Summary", value: message)
                    }

                    if coordinator.iCloudAvailability == .signedOut {
                        LocalMLXInlineNotice(
                            tone: .warning,
                            title: "Sign In Required",
                            message: localizedString(
                                "Sign in to iCloud in System Settings on this device to sync conversations across your Apple devices.",
                                locale: locale
                            )
                        )
                    } else if coordinator.iCloudAvailability == .containerUnavailable {
                        LocalMLXInlineNotice(
                            tone: .warning,
                            title: "iCloud Container Unavailable",
                            message: localizedString(
                                "Container \(iCloudConversationSyncService.containerIdentifier) is unavailable on this build or Apple Account. Verify your Apple Account iCloud Drive settings and Xcode signing capability.",
                                locale: locale
                            )
                        )
                    }

                    if coordinator.lastICloudConflictCount > 0 {
                        LocalMLXInlineNotice(
                            tone: .warning,
                            title: "Sync Conflict Copies Created",
                            message: localizedString(
                                "\(coordinator.lastICloudConflictCount) divergent edit(s) were preserved as conflict copies in History.",
                                locale: locale
                            ),
                            actionTitle: "Open History",
                            onAction: onOpenHistory
                        )
                    }

                    if let error = coordinator.iCloudSyncError {
                        LocalMLXInlineNotice(
                            tone: .error,
                            title: "iCloud Sync Error",
                            message: error,
                            actionTitle: "Retry",
                            onAction: {
                                Task { await coordinator.syncICloudNow() }
                            }
                        )
                    }

                    Button("Sync Now") {
                        Task { await coordinator.syncICloudNow() }
                    }
                    .disabled(!iCloudSyncEnabled || coordinator.isSyncingICloud)
                }
            }

            Section("What Syncs vs. What Stays Local") {
                LocalMLXInlineNotice(
                    tone: .info,
                    message: localizedString(
                        "Syncs conversations, deletion tombstones, titles, pinned flags, project labels, and custom prompts across your private iCloud Drive. Model weights, GPU caches, API keys, MCP secrets, and document workspaces stay strictly on this device.",
                        locale: locale
                    )
                )
            }
        }
        .formStyle(.grouped)
        .task {
            await coordinator?.refreshICloudAvailability()
        }
    }

    private var privacyAndAboutForm: some View {
        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return Form {
            Section("Privacy & Security Guarantees") {
                Text("Inference, document extraction, OCR, and BM25/NaturalLanguage retrieval run locally on Apple Silicon. Hugging Face is contacted only when browsing or downloading models. The optional Local API binds strictly to 127.0.0.1 with a bearer token.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            #if os(macOS)
            Section("Keyboard Shortcuts") {
                LabeledContent("New Conversation", value: "⌘N")
                LabeledContent("Command Palette", value: "⌘K")
                LabeledContent("Focus Composer", value: "⌘L")
                LabeledContent("Toggle Inspector", value: "⌘I")
                LabeledContent("Stop Generation", value: "⌘.")
            }
            #endif

            Section("About Local MLX") {
                LabeledContent("Version", value: "\(appVersion) (\(buildNumber))")
                LabeledContent("License", value: "MIT · Théo Noël (@MrFlappy0)")
                if let repoURL = URL(string: "https://github.com/MrFlappy0/Local-MLX") {
                    Link("View Source on GitHub", destination: repoURL)
                }
            }
        }
        .formStyle(.grouped)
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
