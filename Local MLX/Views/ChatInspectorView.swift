import SwiftUI

struct ChatInspectorView: View {
    let selectedModel: LocalModel?
    let availableModels: [LocalModel]
    let viewModel: LocalChatViewModel
    let generationSettings: GenerationSettingsStore
    let onOpenModels: () -> Void
    let onReloadDraftModel: () -> Void
    let documentStore: LocalDocumentWorkspaceStore
    let promptStore: CustomPromptLibraryStore
    let runtimeMonitor: PlatformRuntimeMonitor

    init(
        selectedModel: LocalModel?,
        availableModels: [LocalModel] = [],
        viewModel: LocalChatViewModel,
        generationSettings: GenerationSettingsStore,
        onOpenModels: @escaping () -> Void,
        onReloadDraftModel: @escaping () -> Void = {},
        documentStore: LocalDocumentWorkspaceStore = .shared,
        promptStore: CustomPromptLibraryStore = .shared,
        runtimeMonitor: PlatformRuntimeMonitor = .shared
    ) {
        self.selectedModel = selectedModel
        self.availableModels = availableModels
        self.viewModel = viewModel
        self.generationSettings = generationSettings
        self.onOpenModels = onOpenModels
        self.onReloadDraftModel = onReloadDraftModel
        self.documentStore = documentStore
        self.promptStore = promptStore
        self.runtimeMonitor = runtimeMonitor
    }

    @Environment(\.locale) private var locale
    @State private var draftInstructions = ""
    @State private var didSyncInitialInstructions = false
    @State private var availableWorkspaces: [DocumentWorkspace] = []
    @State private var customPrompts: [CustomSystemPrompt] = []
    @State private var isSavePromptSheetPresented = false
    @State private var newPromptTitle = ""
    @State private var showAdvancedSampling = false
    @State private var stopSequencesDraft = ""
    @State private var seedDraft = ""
    @State private var isPerformanceDashboardPresented = false
    @State private var inspectorError: String?

    private var isModelBusy: Bool { viewModel.isBusy }

    private func loadInspectorData() async {
        var errors: [String] = []
        do {
            availableWorkspaces = try await documentStore.workspaces()
        } catch {
            errors.append(error.localizedDescription)
        }
        do {
            customPrompts = try await promptStore.prompts()
        } catch {
            errors.append(error.localizedDescription)
        }
        if !errors.isEmpty {
            inspectorError = errors.joined(separator: "\n")
        }
    }

    private func saveCustomPrompt(title: String, content: String) async {
        do {
            customPrompts = try await promptStore.add(title: title, content: content)
        } catch {
            inspectorError = error.localizedDescription
        }
    }

    private func deleteCustomPrompt(_ prompt: CustomSystemPrompt) async {
        do {
            customPrompts = try await promptStore.delete(id: prompt.id)
        } catch {
            inspectorError = error.localizedDescription
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                #if DEBUG
                debugPerformanceBanner
                #endif
                if let inspectorError {
                    LocalMLXInlineNotice(
                        tone: .warning,
                        message: inspectorError,
                        onDismiss: { self.inspectorError = nil }
                    )
                    .padding(.bottom, 10)
                }
                if runtimeMonitor.isThermallyConstrained {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "thermometer.high")
                            .foregroundStyle(LocalMLXTheme.warningTint)
                            .font(.caption)
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("High Device Temperature")
                                .font(.caption.weight(.semibold))
                            Text("Thermal throttling may reduce generation speed. Consider switching to Balanced or Low Memory.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LocalMLXTheme.warningTint.opacity(0.10), in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous)
                            .strokeBorder(LocalMLXTheme.warningTint.opacity(0.28), lineWidth: 1)
                    }
                }
                modelSection
                InspectorLiveTelemetrySection(
                    viewModel: viewModel,
                    generationSettings: generationSettings,
                    thermalState: runtimeMonitor.thermalState,
                    onOpenDashboard: { isPerformanceDashboardPresented = true }
                )
                thinkingAndSamplingSection
                performanceSection
                toolSection
                instructionsSection
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
        .task {
            await loadInspectorData()
        }
        .onAppear {
            if !didSyncInitialInstructions {
                draftInstructions = viewModel.currentSystemInstruction
                didSyncInitialInstructions = true
            }
            stopSequencesDraft = generationSettings.settings.stopSequences.joined(separator: ", ")
            seedDraft = generationSettings.settings.seed.map(String.init) ?? ""
        }
        .onChange(of: viewModel.activeConversationID) { _, _ in
            draftInstructions = viewModel.currentSystemInstruction
        }
        .onChange(of: viewModel.currentSystemInstruction) { _, updated in
            draftInstructions = updated
        }
        .onChange(of: generationSettings.settings.stopSequences) { _, next in
            let currentParsed = next.joined(separator: ", ")
            if stopSequencesDraft != currentParsed {
                stopSequencesDraft = currentParsed
            }
        }
        .onChange(of: generationSettings.settings.seed) { _, next in
            let nextText = next.map(String.init) ?? ""
            if seedDraft != nextText {
                seedDraft = nextText
            }
        }
        .sheet(isPresented: $isSavePromptSheetPresented) {
            NavigationStack {
                Form {
                    TextField("Prompt title", text: $newPromptTitle)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Prompt title")
                    Text(draftInstructions)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(5)
                }
                .formStyle(.grouped)
                .navigationTitle("Save System Prompt")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { isSavePromptSheetPresented = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            let title = newPromptTitle
                            let content = draftInstructions
                            isSavePromptSheetPresented = false
                            Task { await saveCustomPrompt(title: title, content: content) }
                        }
                        .disabled(
                            newPromptTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || draftInstructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || draftInstructions.count > 8_000
                        )
                    }
                }
            }
            #if os(macOS)
            .frame(minWidth: 340, minHeight: 200)
            #endif
            .presentationDetents([.height(250)])
        }
        .sheet(isPresented: $isPerformanceDashboardPresented) {
            PerformanceDashboardSheet(
                throughputSamples: viewModel.liveThroughputSamples,
                currentTokensPerSecond: viewModel.liveTokensPerSecond,
                contextTokenCount: viewModel.contextTokenCount,
                maxContextTokens: generationSettings.settings.effectiveMaxKVSize ?? 32_768,
                memorySnapshot: viewModel.gpuMemorySnapshot,
                hardwareProfile: .current,
                performanceProfile: generationSettings.settings.performanceProfile,
                lastMetrics: viewModel.messages.last(where: { $0.role == .assistant })?.generationMetrics,
                loadDuration: viewModel.lastModelLoadDuration,
                thermalState: runtimeMonitor.thermalState,
                canRunBenchmark: viewModel.loadedModelID != nil && !viewModel.isAppleModelLoaded && !isModelBusy,
                isBenchmarking: viewModel.isBenchmarking,
                benchmarkProgressText: viewModel.benchmarkProgressText,
                onRunBenchmark: {
                    _ = await viewModel.runModelBenchmark(settings: generationSettings.settings)
                },
                onRunProfileSuite: {
                    _ = await viewModel.runReproducibleBenchmarkSuite(settings: generationSettings.settings)
                }
            )
        }
    }

    #if DEBUG
    private var debugPerformanceBanner: some View {
        DebugPerformanceBanner(compact: true)
    }
    #endif

    private var modelSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Active Model", systemImage: "cpu.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if viewModel.loadedModelID != nil {
                    LocalMLXStatusPill(title: "Loaded", symbol: "checkmark.circle.fill")
                }
            }

            if let model = selectedModel {
                Text(model.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .truncationMode(.middle)

                VStack(alignment: .leading, spacing: 6) {
                    if let memoryBytes = viewModel.loadedModelMemoryBytes, memoryBytes > 0 {
                        metricRow(
                            "Tensor memory",
                            value: ByteCountFormatter.string(fromByteCount: Int64(memoryBytes), countStyle: .memory)
                        )
                    }
                    if let snapshot = viewModel.gpuMemorySnapshot {
                        metricRow(
                            "GPU active",
                            value: ByteCountFormatter.string(fromByteCount: Int64(snapshot.activeBytes), countStyle: .memory)
                        )
                    }
                    if let loadDuration = viewModel.lastModelLoadDuration {
                        metricRow(
                            "Load time",
                            value: "\(loadDuration.formatted(.number.precision(.fractionLength(2)).locale(locale))) s"
                        )
                    }
                }

                if let bench = viewModel.lastBenchmarkResult {
                    Divider()
                    HStack(spacing: 10) {
                        if let genTPS = bench.generationTokensPerSecond {
                            Label("\(genTPS, format: .number.precision(.fractionLength(1))) tok/s", systemImage: "bolt.fill")
                        }
                        if let ttft = bench.timeToFirstToken {
                            Label("TTFT \(ttft, format: .number.precision(.fractionLength(2))) s", systemImage: "clock")
                        }
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(LocalMLXTheme.accent)
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        benchmarkButton
                        if viewModel.loadedModelID != nil {
                            unloadButton
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        benchmarkButton
                        if viewModel.loadedModelID != nil {
                            unloadButton
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
                    Image(systemName: "cpu")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text("No model selected")
                        .font(.subheadline.weight(.medium))
                    Button("Choose a Model", action: onOpenModels)
                        .buttonStyle(.borderedProminent)
                        .tint(LocalMLXTheme.accent)
                        .controlSize(.small)
                        .padding(.top, LocalMLXTheme.Spacing.xs)
                }
                .padding(LocalMLXTheme.Spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LocalMLXTheme.Surface.subtle, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous))
            }
        }
        .padding(.vertical, LocalMLXTheme.Spacing.lg)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.Surface.hairline.frame(height: 1)
        }
    }

    private var benchmarkButton: some View {
        Button {
            Task { _ = await viewModel.runModelBenchmark(settings: generationSettings.settings) }
        } label: {
            Label(
                viewModel.isBenchmarking ? "Benchmarking…" : "Benchmark",
                systemImage: "gauge.with.dots.needle.67percent"
            )
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .disabled(viewModel.loadedModelID == nil || isModelBusy)
    }

    private var unloadButton: some View {
        Button {
            Task { _ = await viewModel.unloadModel() }
        } label: {
            Label("Unload", systemImage: "eject")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .disabled(isModelBusy)
    }

    private var thinkingAndSamplingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Sampling", systemImage: "slider.horizontal.3")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Toggle(isOn: Binding(
                get: { generationSettings.settings.enableThinking },
                set: generationSettings.setEnableThinking
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Thinking mode")
                        .font(.subheadline.weight(.medium))
                    Text("Disable for faster direct replies on reasoning models.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Temperature")
                        .font(.caption.weight(.medium))
                    Spacer()
                    Text(generationSettings.settings.temperature, format: .number.precision(.fractionLength(2)))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { generationSettings.settings.temperature },
                        set: generationSettings.setTemperature
                    ),
                    in: GenerationSettings.temperatureRange,
                    step: 0.05
                )
            }

            Stepper(
                value: Binding(
                    get: { generationSettings.settings.maxOutputTokens },
                    set: generationSettings.setMaxOutputTokens
                ),
                in: GenerationSettings.maxOutputTokensRange,
                step: 128
            ) {
                HStack {
                    Text("Max tokens")
                        .font(.caption.weight(.medium))
                    Spacer()
                    Text(generationSettings.settings.maxOutputTokens.formatted())
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            DisclosureGroup("Advanced Sampling & JSON", isExpanded: $showAdvancedSampling) {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Top-p")
                                .font(.caption.weight(.medium))
                            Spacer()
                            Text(generationSettings.settings.topP, format: .number.precision(.fractionLength(2)))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(
                            value: Binding(
                                get: { generationSettings.settings.topP },
                                set: generationSettings.setTopP
                            ),
                            in: GenerationSettings.topPRange,
                            step: 0.05
                        )
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Min-P")
                                .font(.caption.weight(.medium))
                            Spacer()
                            Text(generationSettings.settings.minP ?? 0, format: .number.precision(.fractionLength(2)))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(
                            value: Binding(
                                get: { generationSettings.settings.minP ?? 0 },
                                set: { generationSettings.setMinP($0 <= 0.001 ? nil : $0) }
                            ),
                            in: GenerationSettings.minPRange,
                            step: 0.02
                        )
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Repetition penalty")
                                .font(.caption.weight(.medium))
                            Spacer()
                            Text(generationSettings.settings.repetitionPenalty ?? 1.0, format: .number.precision(.fractionLength(2)))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(
                            value: Binding(
                                get: { generationSettings.settings.repetitionPenalty ?? 1.0 },
                                set: { generationSettings.setRepetitionPenalty($0 <= 1.01 ? nil : $0) }
                            ),
                            in: 1.0...2.0,
                            step: 0.05
                        )
                    }

                    HStack {
                        Text("Seed")
                            .font(.caption.weight(.medium))
                        TextField("Random", text: $seedDraft)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption.monospacedDigit())
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                            .accessibilityLabel("Seed")
                            .onSubmit {
                                let trimmed = seedDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                                generationSettings.setSeed(UInt64(trimmed))
                            }
                            .onChange(of: seedDraft) { _, updated in
                                let trimmed = updated.trimmingCharacters(in: .whitespacesAndNewlines)
                                generationSettings.setSeed(trimmed.isEmpty ? nil : UInt64(trimmed))
                            }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Stop Sequences")
                            .font(.caption.weight(.medium))
                        TextField("e.g. END, </output>", text: $stopSequencesDraft)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption)
                            .accessibilityLabel("Stop Sequences")
                            .onChange(of: stopSequencesDraft) { _, updated in
                                let parts = updated.split(separator: ",").map(String.init)
                                generationSettings.setStopSequences(parts)
                            }
                    }

                    Toggle(isOn: Binding(
                        get: { generationSettings.settings.jsonModeEnabled },
                        set: generationSettings.setJSONModeEnabled
                    )) {
                        Text("Structured JSON Mode")
                            .font(.caption.weight(.medium))
                    }

                    if generationSettings.settings.jsonModeEnabled {
                        TextField(
                            "Optional JSON Schema",
                            text: Binding(
                                get: { generationSettings.settings.jsonSchema },
                                set: generationSettings.setJSONSchema
                            ),
                            axis: .vertical
                        )
                        .lineLimit(2...4)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                        .accessibilityLabel("Optional JSON Schema")
                    }
                }
                .padding(.top, 8)
            }
            .font(.caption.weight(.semibold))
        }
        .padding(.vertical, LocalMLXTheme.Spacing.lg)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.Surface.hairline.frame(height: 1)
        }
    }

    private var performanceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("MLX Engine", systemImage: "bolt.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            LabeledContent("MLX Performance Profile") {
                Picker("MLX Performance Profile", selection: Binding(
                    get: { generationSettings.settings.performanceProfile },
                    set: generationSettings.setPerformanceProfile
                )) {
                    ForEach(MLXPerformanceProfile.allCases) { profile in
                        Text(LocalizedStringKey(profile.displayTitle)).tag(profile)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
            .font(.caption)

            Text(generationSettings.settings.performanceProfile.summaryDescription)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            LabeledContent("KV-Cache Quantization") {
                Picker("KV-Cache Quantization", selection: Binding(
                    get: { generationSettings.settings.kvCacheBits ?? 0 },
                    set: { generationSettings.setKVCacheBits($0 == 0 ? nil : $0) }
                )) {
                    Text("Auto").tag(0)
                    Text("8-bit").tag(8)
                    Text("4-bit").tag(4)
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
            .font(.caption)

            LabeledContent("KV Compression Scheme") {
                Picker("KV Compression Scheme", selection: Binding(
                    get: { generationSettings.settings.kvScheme ?? "" },
                    set: { generationSettings.setKVScheme($0.isEmpty ? nil : $0) }
                )) {
                    Text("Auto").tag("")
                    Text("Affine 8-bit").tag("affine8")
                    Text("Affine 4-bit").tag("affine4")
                    Text("TurboQuant 8v3").tag("turbo8v3")
                    Text("TurboQuant 8v4").tag("turbo8v4")
                    Text("KVarN 4v2").tag("varn4v2")
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
            .font(.caption)

            let eligibleDraftModels = availableModels.filter {
                $0.kind == .text && $0.id != selectedModel?.id
            }
            if selectedModel?.kind == .text && !eligibleDraftModels.isEmpty {
                LabeledContent("Speculative Draft Model") {
                    Picker("Speculative Draft Model", selection: Binding<UUID?>(
                        get: { generationSettings.settings.draftModelID },
                        set: { newID in
                            generationSettings.setDraftModelID(newID)
                            onReloadDraftModel()
                        }
                    )) {
                        Text("Off").tag(Optional<UUID>.none)
                        ForEach(eligibleDraftModels) { draft in
                            Text(draft.name).tag(Optional(draft.id))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .disabled(isModelBusy)
                }
                .font(.caption)
            }

            LabeledContent("Keep-Alive") {
                Picker("Keep-Alive", selection: Binding(
                    get: { viewModel.currentAutoUnloadIntervalSeconds },
                    set: { viewModel.setAutoUnloadInterval($0) }
                )) {
                    Text("5 minutes").tag(300)
                    Text("15 minutes").tag(900)
                    Text("30 minutes").tag(1_800)
                    Text("1 hour").tag(3_600)
                    Text("Never unload").tag(0)
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
            .font(.caption)
        }
        .padding(.vertical, LocalMLXTheme.Spacing.lg)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.Surface.hairline.frame(height: 1)
        }
    }

    private var toolSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Document Tool Calling", systemImage: "wrench.and.screwdriver")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            LabeledContent("Workspace Tool") {
                Picker("Workspace Tool", selection: Binding<UUID?>(
                    get: { viewModel.activeToolWorkspaceID },
                    set: { newID in
                        let match = availableWorkspaces.first(where: { $0.id == newID })
                        viewModel.setActiveToolWorkspace(id: match?.id, name: match?.name)
                    }
                )) {
                    Text("Off").tag(Optional<UUID>.none)
                    ForEach(availableWorkspaces) { workspace in
                        Text(workspace.name).tag(Optional(workspace.id))
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .disabled(isModelBusy)
            }
            .font(.caption)

            Text("Allows the model to search local documents automatically via <tool_call> before replying.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            Toggle(isOn: Binding(
                get: { viewModel.isMCPToolsEnabled },
                set: { enabled in
                    viewModel.isMCPToolsEnabled = enabled
                    if enabled {
                        Task { await viewModel.refreshMCPTools() }
                    }
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Enable Local MCP Tools")
                        .font(.subheadline.weight(.medium))
                    Text(
                        viewModel.availableMCPTools.isEmpty
                            ? "Requires confirmation before running any MCP tool."
                            : "\(viewModel.availableMCPTools.count) local MCP tools ready."
                    )
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }
            .disabled(isModelBusy)
        }
        .padding(.vertical, LocalMLXTheme.Spacing.lg)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.Surface.hairline.frame(height: 1)
        }
    }

    private var instructionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("System Prompt", systemImage: "text.badge.star")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Menu {
                    Section("Built-in Presets") {
                        ForEach(ConversationInstructionPreset.allCases) { preset in
                            Button(preset.title) {
                                draftInstructions = preset.instructions
                                Task { await viewModel.updateSystemInstruction(preset.instructions) }
                            }
                        }
                    }
                    if !customPrompts.isEmpty {
                        Section("Custom Library") {
                            ForEach(customPrompts) { item in
                                Button(item.title) {
                                    draftInstructions = item.content
                                    Task { await viewModel.updateSystemInstruction(item.content) }
                                }
                            }
                        }
                        Menu("Delete Custom Prompt") {
                            ForEach(customPrompts) { item in
                                Button(item.title, role: .destructive) {
                                    Task { await deleteCustomPrompt(item) }
                                }
                            }
                        }
                    }
                } label: {
                    Text("Presets")
                        .font(.caption2)
                }
                .menuStyle(.borderlessButton)
                .disabled(isModelBusy)
            }

            TextEditor(text: $draftInstructions)
                .font(.caption)
                .frame(minHeight: 88, maxHeight: 160)
                .padding(6)
                .background(LocalMLXTheme.Surface.subtle, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous)
                        .strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
                }
                .accessibilityLabel("System Prompt")

            HStack {
                Text("\(draftInstructions.count)/8,000")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Save Prompt") {
                    newPromptTitle = ""
                    isSavePromptSheetPresented = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(draftInstructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button("Apply") {
                    Task { await viewModel.updateSystemInstruction(draftInstructions) }
                }
                .buttonStyle(.borderedProminent)
                .tint(LocalMLXTheme.accent)
                .controlSize(.small)
                .disabled(
                    isModelBusy
                        || draftInstructions.trimmingCharacters(in: .whitespacesAndNewlines) == viewModel.currentSystemInstruction
                        || draftInstructions.count > 8_000
                )
            }
        }
        .padding(.vertical, LocalMLXTheme.Spacing.lg)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.Surface.hairline.frame(height: 1)
        }
    }

    private func metricRow(_ label: LocalizedStringKey, value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .monospacedDigit()
        }
        .font(.caption)
    }
}

private struct InspectorLiveTelemetrySection: View {
    let viewModel: LocalChatViewModel
    let generationSettings: GenerationSettingsStore
    let thermalState: ProcessInfo.ThermalState
    let onOpenDashboard: () -> Void

    var body: some View {
        TelemetryChartView(
            throughputSamples: viewModel.liveThroughputSamples,
            currentTokensPerSecond: viewModel.liveTokensPerSecond,
            contextTokenCount: viewModel.contextTokenCount,
            maxContextTokens: generationSettings.settings.effectiveMaxKVSize ?? 32_768,
            memorySnapshot: viewModel.gpuMemorySnapshot,
            hardwareProfile: .current,
            performanceProfile: generationSettings.settings.performanceProfile,
            lastMetrics: viewModel.messages.last(where: { $0.role == .assistant })?.generationMetrics,
            loadDuration: viewModel.lastModelLoadDuration,
            thermalState: thermalState,
            onOpenDashboard: onOpenDashboard
        )
    }
}
