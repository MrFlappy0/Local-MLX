import SwiftUI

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
    @AppStorage("localMLX.interfaceLanguage") private var interfaceLanguage = "fr"
    @AppStorage(LocalMLXPreferenceKeys.autoUnloadIntervalSeconds) private var autoUnloadIntervalSeconds = 1_800
    @AppStorage("localMLX.iCloudSyncEnabled") private var iCloudSyncEnabled = false
    @AppStorage("localMLX.showMenuBarExtra") private var showMenuBarExtra = true
    @State private var huggingFaceCacheBytes: Int64?
    @State private var huggingFaceCachePath: String?
    @State private var isClearingHFCache = false
    @State private var isClearHFCacheConfirmationPresented = false
    @State private var cacheNotice: String?
    @State private var mcpServers: [LocalMCPServerConfiguration] = []
    @State private var mcpDiscoveredTools: [UUID: [LocalMCPToolDescriptor]] = [:]
    @State private var mcpNotice: String?
    @State private var isAddMCPSheetPresented = false
    @State private var newMCPName = ""
    @State private var newMCPTransport: LocalMCPTransport = {
        #if os(macOS)
        return .stdio
        #else
        return .httpLocalhost
        #endif
    }()
    @State private var newMCPCommandOrURL = ""
    @State private var newMCPArguments = ""
    @State private var benchmarkHistory: [BenchmarkHistoryEntry] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                #if DEBUG
                DebugPerformanceBanner()
                #endif

                Text("Choose how Local MLX looks and behaves. Your conversations and documents remain on this device unless you enable iCloud sync.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                preferencesSection
                iCloudSyncSection
                performanceAndStorageSection
                mcpServersSection
                destinationsSection
                privacySection
            }
            .frame(maxWidth: 760, alignment: .leading)
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollIndicators(.hidden)
        .navigationTitle("Settings")
        .tint(LocalMLXTheme.accent)
        .task {
            await refreshHuggingFaceCacheInfo()
            mcpServers = (try? await LocalMCPClientService.shared.servers()) ?? []
            benchmarkHistory = await BenchmarkHistoryStore.shared.load()
        }
        .sheet(isPresented: $isAddMCPSheetPresented) {
            NavigationStack {
                Form {
                    TextField("Server name", text: $newMCPName)
                    Picker("Transport", selection: $newMCPTransport) {
                        #if os(macOS)
                        Text("Stdio subprocess").tag(LocalMCPTransport.stdio)
                        #endif
                        Text("Localhost HTTP").tag(LocalMCPTransport.httpLocalhost)
                    }
                    TextField(
                        newMCPTransport == .stdio ? "Command (e.g. npx)" : "Localhost URL (http://127.0.0.1:3000)",
                        text: $newMCPCommandOrURL
                    )
                    if newMCPTransport == .stdio {
                        TextField("Arguments (space-separated)", text: $newMCPArguments)
                    }
                }
                .navigationTitle("Add Local MCP Server")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { isAddMCPSheetPresented = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Add") {
                            let args = newMCPArguments.split(separator: " ").map(String.init)
                            let server = LocalMCPServerConfiguration(
                                name: newMCPName,
                                transport: newMCPTransport,
                                commandOrURL: newMCPCommandOrURL,
                                arguments: args,
                                isEnabled: false
                            )
                            isAddMCPSheetPresented = false
                            Task {
                                do {
                                    mcpServers = try await LocalMCPClientService.shared.saveServer(server)
                                    mcpNotice = nil
                                } catch {
                                    mcpNotice = error.localizedDescription
                                }
                            }
                        }
                        .disabled(
                            newMCPName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || newMCPCommandOrURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        )
                    }
                }
            }
            #if os(macOS)
            .frame(minWidth: 420, minHeight: 260)
            #endif
            .presentationDetents([.medium])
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

    private var preferencesSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            sectionHeading("Preferences", detail: "Personalize the interface and manage model memory.")

            Picker("Appearance", selection: $appearance) {
                Text("System").tag("system")
                Text("Light").tag("light")
                Text("Dark").tag("dark")
            }
            .pickerStyle(.segmented)

            Divider()

            Picker("Interface language", selection: $interfaceLanguage) {
                Text("Français").tag("fr")
                Text("English").tag("en")
                Text("System language").tag("system")
            }
            .pickerStyle(.menu)

            #if os(macOS)
            Divider()

            Toggle(isOn: $showMenuBarExtra) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Show in macOS menu bar")
                        .font(.subheadline.weight(.medium))
                    Text("Display GPU memory, throughput, and quick prompt access in the system menu bar.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            #endif

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Picker("Unload model after inactivity", selection: $autoUnloadIntervalSeconds) {
                    Text("Never").tag(0)
                    Text("5 minutes").tag(300)
                    Text("15 minutes").tag(900)
                    Text("30 minutes").tag(1_800)
                    Text("60 minutes").tag(3_600)
                }
                .pickerStyle(.menu)

                Text("Unloading releases the model’s memory after the selected idle period. It does not remove its files; the model loads again when you send the next request.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .localMLXSurface(cornerRadius: 18)
    }

    private var iCloudSyncSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeading(
                "iCloud Conversation Sync",
                detail: "Keep your local conversations accessible across your Mac, iPhone, and iPad."
            )

            Toggle(isOn: $iCloudSyncEnabled) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Sync conversations with iCloud Drive")
                        .font(.subheadline.weight(.medium))
                    Text("Only conversation transcripts are synced to your private iCloud container. Models and local documents remain on each device.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .onChange(of: iCloudSyncEnabled) { _, enabled in
                if enabled, let coordinator {
                    Task { await coordinator.syncICloudNow() }
                }
            }

            if let coordinator {
                HStack(spacing: 12) {
                    if coordinator.isSyncingICloud {
                        ProgressView()
                            .controlSize(.small)
                        Text("Syncing with iCloud…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if coordinator.iCloudAvailability == .available {
                        Label("iCloud Drive ready", systemImage: "icloud.and.arrow.up")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(LocalMLXTheme.accent)
                    } else {
                        Label("iCloud container unavailable in this build", systemImage: "icloud.slash")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button("Sync Now") {
                        Task { await coordinator.syncICloudNow() }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!iCloudSyncEnabled || coordinator.isSyncingICloud)
                }

                if let message = coordinator.lastICloudSyncMessage {
                    Text(message)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                if let error = coordinator.iCloudSyncError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(20)
        .localMLXSurface(cornerRadius: 18)
    }

    private var performanceAndStorageSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeading(
                "MLX Benchmark & Download Cache",
                detail: "Measure on-device throughput for the loaded model and manage temporary Hugging Face cache space."
            )

            if let coordinator {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Built-in Model Benchmark")
                            .font(.subheadline.weight(.medium))
                        Group {
                            if let loadedModelName = coordinator.chatViewModel.loadedModelName {
                                Text(loadedModelName)
                            } else {
                                Text("Load a model in Chat to run a deterministic benchmark.")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if coordinator.chatViewModel.isBenchmarking {
                        ProgressView()
                            .controlSize(.small)
                    }

                    Button("Run Benchmark") {
                        Task {
                            _ = await coordinator.chatViewModel.runModelBenchmark(
                                settings: coordinator.generationSettings.settings
                            )
                            benchmarkHistory = await BenchmarkHistoryStore.shared.load()
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(
                        coordinator.chatViewModel.loadedModelID == nil
                            || coordinator.chatViewModel.isBusy
                    )
                }

                if let result = coordinator.chatViewModel.lastBenchmarkResult {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(result.modelName)
                            .font(.caption.weight(.semibold))
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 14) {
                                benchmarkLabels(for: result)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                benchmarkLabels(for: result)
                            }
                        }
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LocalMLXTheme.subtleFill, in: RoundedRectangle(cornerRadius: LocalMLXTheme.compactCornerRadius, style: .continuous))
                }

                if !benchmarkHistory.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Benchmark History")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Clear", role: .destructive) {
                                Task {
                                    try? await BenchmarkHistoryStore.shared.clear()
                                    benchmarkHistory = []
                                }
                            }
                            .buttonStyle(.plain)
                            .font(.caption)
                            .foregroundStyle(.red)
                        }

                        ForEach(benchmarkHistory.prefix(5)) { entry in
                            HStack(spacing: 8) {
                                Text(entry.modelName)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                if let tps = entry.generationTokensPerSecond {
                                    Text("\(tps, format: .number.precision(.fractionLength(1))) tok/s")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(LocalMLXTheme.accent)
                                }
                            }
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LocalMLXTheme.subtleFill, in: RoundedRectangle(cornerRadius: LocalMLXTheme.compactCornerRadius, style: .continuous))
                }

                Divider()
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Hugging Face Download Cache")
                        .font(.subheadline.weight(.medium))
                    if let bytes = huggingFaceCacheBytes {
                        Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Calculating…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let path = huggingFaceCachePath {
                        Text(path)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }

                Spacer()

                Button("Clear Cache") {
                    isClearHFCacheConfirmationPresented = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(isClearingHFCache || (huggingFaceCacheBytes ?? 0) == 0)
            }

            if let cacheNotice {
                Text(cacheNotice)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .localMLXSurface(cornerRadius: 18)
    }

    private var mcpServersSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                sectionHeading(
                    "Local MCP Servers",
                    detail: "Opt-in local tools via stdio or localhost HTTP. Disabled by default; side-effect calls always require confirmation."
                )
                Button {
                    newMCPName = ""
                    newMCPCommandOrURL = ""
                    newMCPArguments = ""
                    isAddMCPSheetPresented = true
                } label: {
                    Label("Add", systemImage: "plus")
                }
                .localMLXGlassButton()
                .controlSize(.small)
            }

            if mcpServers.isEmpty {
                Text("No local MCP servers configured.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(mcpServers) { server in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Toggle("", isOn: Binding(
                                get: { server.isEnabled },
                                set: { enabled in
                                    var updated = server
                                    updated.isEnabled = enabled
                                    Task {
                                        if let saved = try? await LocalMCPClientService.shared.saveServer(updated) {
                                            mcpServers = saved
                                        }
                                    }
                                }
                            ))
                            .labelsHidden()

                            VStack(alignment: .leading, spacing: 2) {
                                Text(server.name)
                                    .font(.subheadline.weight(.medium))
                                Text("\(server.commandOrURL) \(server.arguments.joined(separator: " "))")
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer()

                            Button("Test Tools") {
                                Task {
                                    do {
                                        let tools = try await LocalMCPClientService.shared.discoverTools(for: server)
                                        mcpDiscoveredTools[server.id] = tools
                                        mcpNotice = nil
                                    } catch {
                                        mcpNotice = error.localizedDescription
                                    }
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button(role: .destructive) {
                                Task {
                                    if let remaining = try? await LocalMCPClientService.shared.deleteServer(id: server.id) {
                                        mcpServers = remaining
                                    }
                                    mcpDiscoveredTools.removeValue(forKey: server.id)
                                }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }

                        if let tools = mcpDiscoveredTools[server.id], !tools.isEmpty {
                            Text(tools.map(\.name).joined(separator: ", "))
                                .font(.caption2.monospaced())
                                .foregroundStyle(LocalMLXTheme.accent)
                        }
                    }
                    .padding(10)
                    .background(LocalMLXTheme.subtleFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }

            if let mcpNotice {
                Text(mcpNotice)
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
        }
        .padding(20)
        .localMLXSurface(cornerRadius: 18)
    }

    private var destinationsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeading("Manage Local MLX", detail: "Open the settings for each part of your workspace.")
                .padding(.bottom, 12)

            destinationRow(
                "Models",
                detail: "Choose, import, browse, or remove local models.",
                symbol: "square.stack.3d.up",
                action: onOpenModels
            )
            Divider().padding(.leading, 54)
            destinationRow(
                "Generation",
                detail: "Adjust MLX performance, response length, and sampling behavior.",
                symbol: "slider.horizontal.3",
                action: onOpenGeneration
            )
            Divider().padding(.leading, 54)
            destinationRow(
                "History and backups",
                detail: "Export or restore conversations and choose their storage folder.",
                symbol: "clock.arrow.circlepath",
                action: onOpenHistory
            )
            Divider().padding(.leading, 54)
            destinationRow(
                "Local API",
                detail: "Connect local tools to the model when you enable the server.",
                symbol: "network",
                action: onOpenLocalAPI
            )
        }
        .padding(20)
        .localMLXSurface(cornerRadius: 18)
    }

    private var privacySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Your data stays local", systemImage: "lock.shield")
                .font(.headline)
            Text("Conversations, documents, and model responses are processed on this device. The model catalog and downloads require an internet connection.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .localMLXSurface(cornerRadius: 18)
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

    @ViewBuilder
    private func benchmarkLabels(for result: ModelBenchmarkResult) -> some View {
        if let genTPS = result.generationTokensPerSecond {
            let genSpeed = genTPS.formatted(.number.precision(.fractionLength(1)).locale(locale))
            Label("\(genSpeed) tok/s", systemImage: "bolt.fill")
        }

        if let prefillTPS = result.prefillTokensPerSecond {
            let prefillSpeed = prefillTPS.formatted(.number.precision(.fractionLength(0)).locale(locale))
            Label("Prefill \(prefillSpeed) tok/s", systemImage: "gauge.with.dots.needle.67percent")
        }

        if let ttft = result.timeToFirstToken {
            let formattedTTFT = ttft.formatted(.number.precision(.fractionLength(2)).locale(locale))
            Label("TTFT \(formattedTTFT) s", systemImage: "clock")
        }

        if let peak = result.peakMemoryBytes {
            Label(
                ByteCountFormatter.string(fromByteCount: Int64(peak), countStyle: .memory),
                systemImage: "memorychip"
            )
        }
    }

    private func sectionHeading(_ title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func destinationRow(
        _ title: LocalizedStringKey,
        detail: LocalizedStringKey,
        symbol: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.body.weight(.medium))
                    .foregroundStyle(LocalMLXTheme.accent)
                    .frame(width: 28)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
            .padding(.vertical, 11)
        }
        .buttonStyle(.plain)
        .accessibilityHint(detail)
    }
}
