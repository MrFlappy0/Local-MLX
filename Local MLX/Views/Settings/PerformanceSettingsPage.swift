import SwiftUI

struct PerformanceSettingsPage: View {
    let coordinator: AppCoordinator?
    let benchmarkHistoryStore: BenchmarkHistoryStore
    let hardwareProfile: AppleSiliconHardwareProfile
    @Binding var benchmarkHistory: [BenchmarkHistoryEntry]
    @Binding var benchmarkHistoryError: String?
    @Binding var isPerformanceDashboardPresented: Bool

    @Environment(\.locale) private var locale
    @AppStorage(LocalMLXPreferenceKeys.autoUnloadIntervalSeconds) private var autoUnloadIntervalSeconds = 1_800
    @State private var isBenchmarkHistoryExpanded = false

    var body: some View {
        SettingsForm {
            Section {
                SettingsPageHeader(.performance, detail: "Speed and memory of the model running on this device.")
            }

            if let benchmarkHistoryError {
                Section {
                    LocalMLXInlineNotice(
                        tone: .warning,
                        message: benchmarkHistoryError,
                        onDismiss: { self.benchmarkHistoryError = nil }
                    )
                }
            }

            if let coordinator {
                RuntimeStatusSections(viewModel: coordinator.chatViewModel)
            }

            Section {
                LabeledContent {
                    Text(verbatim: "MLX Swift · Metal")
                } label: {
                    Label("Inference engine", systemImage: "bolt.horizontal")
                        .labelStyle(.settingsRow)
                }
                LabeledContent {
                    Text("Safetensors")
                } label: {
                    Label("Model format", systemImage: "shippingbox")
                        .labelStyle(.settingsRow)
                }
            } header: {
                Text("Engine")
            } footer: {
                Text("Every reply is computed on this device.")
            }

            Section("Apple Silicon Hardware") {
                LabeledContent {
                    Text(hardwareProfile.chipName)
                } label: {
                    Label("Chip", systemImage: "cpu")
                        .labelStyle(.settingsRow)
                }
                LabeledContent {
                    Text(formattedBytes(Int64(hardwareProfile.physicalMemoryBytes), style: .memory))
                } label: {
                    Label("Unified Memory", systemImage: "memorychip")
                        .labelStyle(.settingsRow)
                }
                LabeledContent {
                    Text("\(Int(hardwareProfile.memoryBandwidthGBPerSecond)) GB/s")
                } label: {
                    Label("Estimated Bandwidth", systemImage: "arrow.left.arrow.right")
                        .labelStyle(.settingsRow)
                }
                if let workingSet = hardwareProfile.recommendedMaxWorkingSetBytes {
                    LabeledContent {
                        Text(formattedBytes(Int64(workingSet), style: .memory))
                    } label: {
                        Label("Metal Working Set", systemImage: "square.stack.3d.down.right")
                            .labelStyle(.settingsRow)
                    }
                }
                if let cores = hardwareProfile.performanceCoreCount {
                    LabeledContent {
                        Text("\(cores)")
                    } label: {
                        Label("Performance Cores", systemImage: "square.grid.2x2")
                            .labelStyle(.settingsRow)
                    }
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

                if let coordinator {
                    DisclosureGroup("Advanced") {
                        Picker("Context Cache Precision", selection: setting(\.kvCacheBits, in: coordinator)) {
                            Text("Automatic").tag(Int?.none)
                            Text("8-bit").tag(Int?.some(8))
                            Text("4-bit, least memory").tag(Int?.some(4))
                        }
                        Picker("Prompt Batch Size", selection: setting(\.prefillStepSize, in: coordinator)) {
                            Text("Automatic").tag(Int?.none)
                            ForEach([256, 512, 1_024, 2_048], id: \.self) { size in
                                Text(verbatim: size.formatted()).tag(Int?.some(size))
                            }
                        }
                        Text("Lower precision keeps long chats in less memory. A larger batch reads long prompts faster but uses more memory.")
                            .font(.caption)
                            .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    }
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
                        .labelStyle(.settingsRow)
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
                    .disabled(coordinator.chatViewModel.loadedModelID == nil || coordinator.chatViewModel.isAppleModelLoaded || coordinator.chatViewModel.isBusy)

                    if coordinator.chatViewModel.loadedModelID == nil {
                        Text("Load a model in Chat to run a deterministic benchmark.")
                            .font(LocalMLXTheme.Typography.metadata)
                            .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    }

                    if let result = coordinator.chatViewModel.lastBenchmarkResult {
                        LabeledContent(result.modelName) {
                            HStack(spacing: 10) {
                                if let tps = result.generationTokensPerSecond {
                                    Text("\(tps, format: .number.precision(.fractionLength(1))) tok/s")
                                }
                                if let ttft = result.timeToFirstToken {
                                    Text("TTFT \(ttft, format: .number.precision(.fractionLength(2))) s")
                                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                                }
                            }
                            .font(.caption.monospacedDigit())
                        }
                    }
                }

            }

            ModelDefaultsSettingsSections(coordinator: coordinator)

            if !benchmarkHistory.isEmpty {
                Section {
                    DisclosureGroup("Recent Benchmark History (\(benchmarkHistory.count))", isExpanded: $isBenchmarkHistoryExpanded) {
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
    }

    private func setting(
        _ keyPath: WritableKeyPath<GenerationSettings, Int?>,
        in coordinator: AppCoordinator
    ) -> Binding<Int?> {
        Binding(
            get: { coordinator.generationSettings.settings[keyPath: keyPath] },
            set: { value in
                var updated = coordinator.generationSettings.settings
                updated[keyPath: keyPath] = value
                coordinator.generationSettings.update(updated)
            }
        )
    }
}

/// The dashboard sheet opened from the performance page.
struct SettingsPerformanceDashboard: View {
    let coordinator: AppCoordinator?
    let benchmarkHistoryStore: BenchmarkHistoryStore
    let hardwareProfile: AppleSiliconHardwareProfile
    let runtimeMonitor: PlatformRuntimeMonitor
    @Binding var benchmarkHistory: [BenchmarkHistoryEntry]

    var body: some View {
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
                canRunBenchmark: coordinator.chatViewModel.loadedModelID != nil && !coordinator.chatViewModel.isAppleModelLoaded && !isBusy,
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
}
