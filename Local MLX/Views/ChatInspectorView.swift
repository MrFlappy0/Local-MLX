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
    @State var draftInstructions = ""
    @State private var didSyncInitialInstructions = false
    @State var availableWorkspaces: [DocumentWorkspace] = []
    @State var customPrompts: [CustomSystemPrompt] = []
    @State var isSavePromptSheetPresented = false
    @State var newPromptTitle = ""
    @State var showAdvancedSampling = false
    @State var stopSequencesDraft = ""
    @State var seedDraft = ""
    @State private var isPerformanceDashboardPresented = false
    @State private var inspectorError: String?

    var isModelBusy: Bool { viewModel.isBusy }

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

    func deleteCustomPrompt(_ prompt: CustomSystemPrompt) async {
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
                    Text("Placeholders: {selection} is the message field, {clipboard}, {date}")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .formStyle(.grouped)
                .localizedNavigationTitle("Save System Prompt")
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
            InspectorPerformanceSheet(
                viewModel: viewModel,
                generationSettings: generationSettings,
                thermalState: runtimeMonitor.thermalState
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
                            value: formattedBytes(Int64(memoryBytes), style: .memory)
                        )
                    }
                    if let snapshot = viewModel.gpuMemorySnapshot {
                        metricRow(
                            "GPU active",
                            value: formattedBytes(Int64(snapshot.activeBytes), style: .memory)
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
                            Label("\(genTPS, format: .number.precision(.fractionLength(1)).locale(locale)) tok/s", systemImage: "bolt.fill")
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
        .inspectorSection()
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
        .disabled(viewModel.loadedModelID == nil || viewModel.isAppleModelLoaded || isModelBusy)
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

extension View {
    /// Shared spacing and bottom hairline of one inspector section.
    func inspectorSection() -> some View {
        padding(.vertical, LocalMLXTheme.Spacing.lg)
            .overlay(alignment: .bottom) {
                LocalMLXTheme.Surface.hairline.frame(height: 1)
            }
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
            lastMetrics: viewModel.lastReplyMetrics,
            loadDuration: viewModel.lastModelLoadDuration,
            thermalState: thermalState,
            onOpenDashboard: onOpenDashboard
        )
    }
}

/// Reads the live values itself, so that they do not redraw the whole inspector.
private struct InspectorPerformanceSheet: View {
    let viewModel: LocalChatViewModel
    let generationSettings: GenerationSettingsStore
    let thermalState: ProcessInfo.ThermalState

    var body: some View {
        PerformanceDashboardSheet(
            throughputSamples: viewModel.liveThroughputSamples,
            currentTokensPerSecond: viewModel.liveTokensPerSecond,
            contextTokenCount: viewModel.contextTokenCount,
            maxContextTokens: generationSettings.settings.effectiveMaxKVSize ?? 32_768,
            memorySnapshot: viewModel.gpuMemorySnapshot,
            hardwareProfile: .current,
            performanceProfile: generationSettings.settings.performanceProfile,
            lastMetrics: viewModel.lastReplyMetrics,
            loadDuration: viewModel.lastModelLoadDuration,
            thermalState: thermalState,
            canRunBenchmark: viewModel.loadedModelID != nil && !viewModel.isAppleModelLoaded && !viewModel.isBusy,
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
