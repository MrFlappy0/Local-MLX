import SwiftUI

enum SettingsCategory: String, CaseIterable, Hashable, Identifiable {
    case general
    case appearance
    case chatAndGeneration
    case performance
    case storage
    case skills
    case mcp
    case localAPI
    case iCloud
    case privacy

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .general: "General"
        case .appearance: "Appearance"
        case .chatAndGeneration: "Chat & Generation"
        case .performance: "Performance"
        case .storage: "Models & Storage"
        case .skills: "Skills"
        case .mcp: "MCP & Integrations"
        case .localAPI: "Local API"
        case .iCloud: "iCloud Sync"
        case .privacy: "Privacy & About"
        }
    }

    var searchTerms: String {
        switch self {
        case .general: "general language startup menu bar history"
        case .appearance: "appearance theme light dark system"
        case .chatAndGeneration: "chat generation sampling temperature top-p thinking seed context"
        case .performance: "performance mlx hardware memory unload benchmark profile gpu"
        case .storage: "models storage hugging face cache clear download folder"
        case .skills: "skills import markdown zip instructions"
        case .mcp: "mcp tools integrations filesystem git sqlite localhost"
        case .localAPI: "local api server loopback token openai"
        case .iCloud: "icloud sync drive backup conversations"
        case .privacy: "privacy security shortcuts about license github"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintbrush"
        case .chatAndGeneration: "slider.horizontal.3"
        case .performance: "gauge.with.dots.needle.67percent"
        case .storage: "internaldrive"
        case .skills: "sparkles.rectangle.stack"
        case .mcp: "wrench.and.screwdriver"
        case .localAPI: "network"
        case .iCloud: "icloud"
        case .privacy: "lock.shield"
        }
    }
}

struct AppSettingsView: View {
    let coordinator: AppCoordinator?
    let onOpenModels: () -> Void
    let onOpenHistory: () -> Void
    let onOpenGeneration: () -> Void
    let onOpenLocalAPI: () -> Void

    init(
        coordinator: AppCoordinator? = nil,
        onOpenModels: @escaping () -> Void,
        onOpenHistory: @escaping () -> Void,
        onOpenGeneration: @escaping () -> Void,
        onOpenLocalAPI: @escaping () -> Void
    ) {
        self.coordinator = coordinator
        self.onOpenModels = onOpenModels
        self.onOpenHistory = onOpenHistory
        self.onOpenGeneration = onOpenGeneration
        self.onOpenLocalAPI = onOpenLocalAPI
    }

    @Environment(\.locale) private var locale
    @AppStorage("localMLX.appearance") private var appearance = "system"
    @AppStorage("localMLX.interfaceLanguage") private var interfaceLanguage = "en"
    @AppStorage(LocalMLXPreferenceKeys.autoUnloadIntervalSeconds) private var autoUnloadIntervalSeconds = 1_800
    @AppStorage("localMLX.iCloudSyncEnabled") private var iCloudSyncEnabled = false
    @AppStorage("localMLX.showMenuBarExtra") private var showMenuBarExtra = true

    @State private var selectedCategory: SettingsCategory = .general
    @State private var settingsSearch = ""
    @State private var huggingFaceCacheBytes: Int64?
    @State private var huggingFaceCachePath: String?
    @State private var isClearingHFCache = false
    @State private var isClearHFCacheConfirmationPresented = false
    @State private var cacheNotice: String?
    @State private var benchmarkHistory: [BenchmarkHistoryEntry] = []
    @State private var benchmarkHistoryError: String?
    @State private var isPerformanceDashboardPresented = false

    private let hardwareProfile = AppleSiliconHardwareProfile.current

    private var filteredCategories: [SettingsCategory] {
        let query = settingsSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return SettingsCategory.allCases }
        return SettingsCategory.allCases.filter { $0.searchTerms.localizedStandardContains(query) }
    }

    var body: some View {
        Group {
            #if os(macOS)
            ViewThatFits(in: .horizontal) {
                HSplitView {
                    macOSSettingsSidebar
                        .frame(minWidth: 205, idealWidth: 230, maxWidth: 270)

                    settingsDetailView
                        .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
                }

                VStack(spacing: 0) {
                    Picker("Category", selection: $selectedCategory) {
                        ForEach(SettingsCategory.allCases) { category in
                            Text(category.title).tag(category)
                        }
                    }
                    .pickerStyle(.menu)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)

                    Divider()
                    settingsDetailView
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            #else
            VStack(spacing: 0) {
                Picker("Category", selection: $selectedCategory) {
                    ForEach(SettingsCategory.allCases) { category in
                        Text(category.title).tag(category)
                    }
                }
                .pickerStyle(.menu)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                Divider()
                settingsDetailView
            }
            #endif
        }
        .background(LocalMLXTheme.canvasBackground)
        .navigationTitle("Settings")
        .tint(LocalMLXTheme.accent)
        .alert(
            "Error",
            isPresented: Binding(
                get: { benchmarkHistoryError != nil },
                set: { if !$0 { benchmarkHistoryError = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                benchmarkHistoryError = nil
            }
        } message: {
            if let benchmarkHistoryError {
                Text(benchmarkHistoryError)
            }
        }
        .task {
            await refreshHuggingFaceCacheInfo()
            benchmarkHistory = await BenchmarkHistoryStore.shared.load()
        }
        .sheet(isPresented: $isPerformanceDashboardPresented) {
            if let coordinator {
                let isBusy = coordinator.chatViewModel.isGenerating
                    || coordinator.chatViewModel.isLoadingModel
                    || coordinator.chatViewModel.isServingExternalRequest
                PerformanceDashboardSheet(
                    throughputSamples: coordinator.chatViewModel.liveThroughputSamples,
                    currentTokensPerSecond: coordinator.chatViewModel.liveTokensPerSecond,
                    contextTokenCount: coordinator.chatViewModel.contextTokenCount,
                    maxContextTokens: coordinator.generationSettings.settings.effectiveMaxKVSize ?? 32_768,
                    memorySnapshot: coordinator.chatViewModel.gpuMemorySnapshot,
                    hardwareProfile: hardwareProfile,
                    performanceProfile: coordinator.generationSettings.settings.performanceProfile,
                    lastMetrics: coordinator.chatViewModel.messages.last(where: { $0.role == .assistant })?.generationMetrics,
                    loadDuration: coordinator.chatViewModel.lastModelLoadDuration,
                    thermalState: PlatformRuntimeMonitor.shared.thermalState,
                    canRunBenchmark: coordinator.chatViewModel.loadedModelID != nil && !isBusy,
                    isBenchmarking: coordinator.chatViewModel.isBenchmarking,
                    benchmarkProgressText: coordinator.chatViewModel.benchmarkProgressText,
                    onRunBenchmark: {
                        _ = await coordinator.chatViewModel.runModelBenchmark(
                            settings: coordinator.generationSettings.settings
                        )
                        benchmarkHistory = await BenchmarkHistoryStore.shared.load()
                    },
                    onRunProfileSuite: {
                        _ = await coordinator.chatViewModel.runReproducibleBenchmarkSuite(
                            settings: coordinator.generationSettings.settings
                        )
                        benchmarkHistory = await BenchmarkHistoryStore.shared.load()
                    }
                )
            } else {
                PerformanceDashboardSheet(
                    throughputSamples: [],
                    currentTokensPerSecond: nil,
                    contextTokenCount: nil,
                    maxContextTokens: 32_768,
                    memorySnapshot: nil,
                    hardwareProfile: hardwareProfile,
                    performanceProfile: .platformDefault,
                    lastMetrics: nil,
                    loadDuration: nil,
                    thermalState: PlatformRuntimeMonitor.shared.thermalState,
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

    #if os(macOS)
    private var macOSSettingsSidebar: some View {
        VStack(spacing: 8) {
            TextField("Search settings", text: $settingsSearch)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 12)
                .padding(.top, 12)

            List(selection: $selectedCategory) {
                ForEach(filteredCategories) { category in
                    Label(category.title, systemImage: category.symbol)
                        .tag(category)
                }
            }
            .listStyle(.sidebar)
        }
    }
    #endif

    @ViewBuilder
    private var settingsDetailView: some View {
        switch selectedCategory {
        case .general:
            generalForm
        case .appearance:
            appearanceForm
        case .chatAndGeneration:
            if let coordinator {
                GenerationSettingsView(store: coordinator.generationSettings)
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
        case .skills:
            SkillsCenterView(
                chatViewModel: coordinator?.chatViewModel,
                isEmbeddedInSettings: true
            )
            .padding(16)
        case .mcp:
            MCPIntegrationsView(
                selectedModelName: coordinator?.modelLibrary.selectedModel?.name,
                onRefreshChatTools: {
                    await coordinator?.chatViewModel.refreshMCPTools()
                }
            )
        case .localAPI:
            if let coordinator {
                LocalAPIServerSettingsView(server: coordinator.localAPIServer)
            } else {
                Form {
                    Section("Local API") {
                        Button("Open Local API Settings…", action: onOpenLocalAPI)
                    }
                }
                .formStyle(.grouped)
            }
        case .iCloud:
            iCloudForm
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

            Section("Language & Region") {
                Picker("Interface language", selection: $interfaceLanguage) {
                    Text("English").tag("en")
                    Text("Français").tag("fr")
                    Text("System language").tag("system")
                }
            }

            #if os(macOS)
            Section("Menu Bar") {
                Toggle("Show Local MLX in menu bar", isOn: $showMenuBarExtra)
                Text("Displays GPU memory, decode speed, and quick prompt entry from the macOS menu bar.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            #endif

            Section("Quick Navigation") {
                Button("Manage Installed Models…", action: onOpenModels)
                Button("Conversation History & Backups…", action: onOpenHistory)
                Button("Generation Defaults…", action: onOpenGeneration)
                Button("Loopback Local API…", action: onOpenLocalAPI)
            }
        }
        .formStyle(.grouped)
    }

    private var appearanceForm: some View {
        Form {
            Section("Theme") {
                Picker("Appearance", selection: $appearance) {
                    Text("System").tag("system")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }
                .pickerStyle(.segmented)
            }
        }
        .formStyle(.grouped)
    }

    private var performanceForm: some View {
        Form {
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

            Section("MLX Execution Policy") {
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
                            Text(profile.displayTitle).tag(profile)
                        }
                    }
                    Text(coordinator.generationSettings.settings.performanceProfile.summaryDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Picker("Unload model after inactivity", selection: $autoUnloadIntervalSeconds) {
                    Text("Never").tag(0)
                    Text("5 minutes").tag(300)
                    Text("15 minutes").tag(900)
                    Text("30 minutes").tag(1_800)
                    Text("60 minutes").tag(3_600)
                }
                Text("Releases GPU memory when idle without removing downloaded files. Browsing conversations never forces a model reload.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
                            benchmarkHistory = await BenchmarkHistoryStore.shared.load()
                        }
                    }
                    .disabled(coordinator.chatViewModel.loadedModelID == nil || coordinator.chatViewModel.isBusy)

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
                                    try await BenchmarkHistoryStore.shared.clear()
                                    benchmarkHistory = []
                                } catch {
                                    benchmarkHistoryError = String(
                                        localized: "Could not clear benchmark history: \(error.localizedDescription)"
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
                    Text(cacheNotice)
                        .font(.caption)
                        .foregroundStyle(.secondary)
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

                Text("Syncs conversations, branches, titles, projects, pinned status, and custom prompts. Model weights, GPU caches, API keys, MCP secrets, and local documents never leave this device.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let coordinator {
                    LabeledContent("Container Status") {
                        if coordinator.isSyncingICloud {
                            ProgressView().controlSize(.small)
                        } else if coordinator.iCloudAvailability == .available {
                            Label("iCloud Drive ready", systemImage: "icloud.and.arrow.up")
                                .foregroundStyle(LocalMLXTheme.accent)
                        } else {
                            Label("Unavailable in this build", systemImage: "icloud.slash")
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button("Sync Now") {
                        Task { await coordinator.syncICloudNow() }
                    }
                    .disabled(!iCloudSyncEnabled || coordinator.isSyncingICloud)

                    if let message = coordinator.lastICloudSyncMessage {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let error = coordinator.iCloudSyncError {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var privacyAndAboutForm: some View {
        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return Form {
            Section("Privacy & Security Guarantees") {
                Text("Inference, document extraction, OCR, and BM25 retrieval run locally on Apple Silicon. Hugging Face is contacted only when browsing or downloading models. The optional Local API binds strictly to 127.0.0.1 with an ephemeral bearer token.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section("Keyboard Shortcuts") {
                LabeledContent("New Conversation", value: "⌘N")
                LabeledContent("Command Palette", value: "⌘K")
                LabeledContent("Focus Composer", value: "⌘L")
                LabeledContent("Toggle Inspector", value: "⌘I")
                LabeledContent("Stop Generation", value: "⌘.")
            }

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
            cacheNotice = localizedString("Hugging Face download cache cleared.", locale: locale)
        } catch {
            cacheNotice = error.localizedDescription
        }
    }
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
