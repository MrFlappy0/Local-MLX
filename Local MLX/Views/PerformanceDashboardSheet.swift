import Charts
import Observation
import SwiftUI
import UniformTypeIdentifiers

struct PerformanceDashboardSheet: View {
    enum ComparisonMetric: String, CaseIterable, Identifiable {
        case decodeTPS = "Decode (tok/s)"
        case prefillTPS = "Prefill (tok/s)"
        case ttftMs = "TTFT (ms)"

        var id: String { rawValue }

        var title: LocalizedStringKey {
            LocalizedStringKey(rawValue)
        }
    }

    var benchmarkHistoryStore: BenchmarkHistoryStore = .shared

    let throughputSamples: [ThroughputSample]
    let currentTokensPerSecond: Double?
    let contextTokenCount: Int?
    let maxContextTokens: Int?
    let memorySnapshot: MLXMemorySnapshot?
    let hardwareProfile: AppleSiliconHardwareProfile
    let performanceProfile: MLXPerformanceProfile
    let lastMetrics: GenerationMetrics?
    let loadDuration: TimeInterval?
    let thermalState: ProcessInfo.ThermalState
    let canRunBenchmark: Bool
    let isBenchmarking: Bool
    let benchmarkProgressText: String?
    let onRunBenchmark: (() async -> Void)?
    let onRunProfileSuite: (() async -> Void)?
    let previewEntries: [BenchmarkHistoryEntry]?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var entries: [BenchmarkHistoryEntry]
    @State private var selectedMetric: ComparisonMetric = .decodeTPS
    @State private var exportDocument: BenchmarkExportDocument?
    @State private var exportContentType: UTType = .json
    @State private var exportFilename = "local-mlx-benchmarks.json"
    @State private var isExporterPresented = false
    @State private var benchmarkHistoryError: String?

    init(
        benchmarkHistoryStore: BenchmarkHistoryStore = .shared,
        throughputSamples: [ThroughputSample],
        currentTokensPerSecond: Double?,
        contextTokenCount: Int?,
        maxContextTokens: Int?,
        memorySnapshot: MLXMemorySnapshot?,
        hardwareProfile: AppleSiliconHardwareProfile,
        performanceProfile: MLXPerformanceProfile,
        lastMetrics: GenerationMetrics?,
        loadDuration: TimeInterval?,
        thermalState: ProcessInfo.ThermalState,
        canRunBenchmark: Bool,
        isBenchmarking: Bool,
        benchmarkProgressText: String? = nil,
        onRunBenchmark: (() async -> Void)?,
        onRunProfileSuite: (() async -> Void)? = nil,
        previewEntries: [BenchmarkHistoryEntry]? = nil
    ) {
        self.benchmarkHistoryStore = benchmarkHistoryStore
        self.throughputSamples = throughputSamples
        self.currentTokensPerSecond = currentTokensPerSecond
        self.contextTokenCount = contextTokenCount
        self.maxContextTokens = maxContextTokens
        self.memorySnapshot = memorySnapshot
        self.hardwareProfile = hardwareProfile
        self.performanceProfile = performanceProfile
        self.lastMetrics = lastMetrics
        self.loadDuration = loadDuration
        self.thermalState = thermalState
        self.canRunBenchmark = canRunBenchmark
        self.isBenchmarking = isBenchmarking
        self.benchmarkProgressText = benchmarkProgressText
        self.onRunBenchmark = onRunBenchmark
        self.onRunProfileSuite = onRunProfileSuite
        self.previewEntries = previewEntries
        _entries = State(initialValue: previewEntries ?? [])
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    hardwareCard
                    TelemetryChartView(
                        throughputSamples: throughputSamples,
                        currentTokensPerSecond: currentTokensPerSecond,
                        contextTokenCount: contextTokenCount,
                        maxContextTokens: maxContextTokens,
                        memorySnapshot: memorySnapshot,
                        hardwareProfile: hardwareProfile,
                        performanceProfile: performanceProfile,
                        lastMetrics: lastMetrics,
                        loadDuration: loadDuration,
                        thermalState: thermalState
                    )
                    benchmarkComparisonCard
                }
                .padding(20)
            }
            .background(LocalMLXTheme.canvasBackground)
            .localizedNavigationTitle("Performance & Telemetry")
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
            .toolbar {
                ToolbarItemGroup(placement: .automatic) {
                    if let onRunBenchmark {
                        Button {
                            Task {
                                await onRunBenchmark()
                                entries = await benchmarkHistoryStore.load()
                            }
                        } label: {
                            Label(isBenchmarking ? "Running…" : "Quick Benchmark", systemImage: "gauge.with.dots.needle.67percent")
                        }
                        .disabled(!canRunBenchmark || isBenchmarking)
                    }

                    if let onRunProfileSuite {
                        Button {
                            Task {
                                await onRunProfileSuite()
                                entries = await benchmarkHistoryStore.load()
                            }
                        } label: {
                            Label("Run 5-Profile Suite", systemImage: "square.grid.3x2")
                        }
                        .disabled(!canRunBenchmark || isBenchmarking)
                    }

                    Menu {
                        Button("Export JSON…") {
                            do {
                                let data = try BenchmarkHistoryStore.exportJSON(entries: entries)
                                exportDocument = BenchmarkExportDocument(data: data)
                                exportContentType = .json
                                exportFilename = "local-mlx-benchmarks.json"
                                isExporterPresented = true
                            } catch {
                                benchmarkHistoryError = localizedString(
                                    "Could not export benchmark history: \(error.localizedDescription)",
                                    locale: locale
                                )
                            }
                        }
                        .disabled(entries.isEmpty)

                        Button("Export CSV…") {
                            let csv = BenchmarkHistoryStore.exportCSV(entries: entries)
                            exportDocument = BenchmarkExportDocument(data: Data(csv.utf8))
                            exportContentType = .commaSeparatedText
                            exportFilename = "local-mlx-benchmarks.csv"
                            isExporterPresented = true
                        }
                        .disabled(entries.isEmpty)

                        Divider()

                        Button("Clear History", role: .destructive) {
                            Task {
                                do {
                                    try await benchmarkHistoryStore.clear()
                                    entries = []
                                } catch {
                                    benchmarkHistoryError = localizedString(
                                        "Could not clear benchmark history: \(error.localizedDescription)",
                                        locale: locale
                                    )
                                }
                            }
                        }
                        .disabled(entries.isEmpty)
                    } label: {
                        Label("Export", systemImage: "square.and.arrow.up")
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .keyboardShortcut(.defaultAction)
                }
            }
            .task {
                if previewEntries == nil {
                    entries = await benchmarkHistoryStore.load()
                }
            }
            .fileExporter(
                isPresented: $isExporterPresented,
                document: exportDocument,
                contentType: exportContentType,
                defaultFilename: exportFilename
            ) { result in
                if case .failure(let error) = result {
                    let nsError = error as NSError
                    if nsError.domain != NSCocoaErrorDomain || nsError.code != NSUserCancelledError {
                        benchmarkHistoryError = localizedString(
                            "Could not save benchmark export: \(error.localizedDescription)",
                            locale: locale
                        )
                    }
                }
                exportDocument = nil
            }
        }
        #if os(macOS)
        .frame(minWidth: 740, minHeight: 580)
        #endif
    }

    private var hardwareCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Apple Silicon Hardware", systemImage: "cpu")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if hardwareProfile.isFallbackUnknownChip {
                    Text("Adaptive Fallback")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], alignment: .leading, spacing: 10) {
                hardwareItem(title: "Chip", value: hardwareProfile.chipName)
                hardwareItem(
                    title: "Unified Memory",
                    value: ByteCountFormatter.string(fromByteCount: Int64(hardwareProfile.physicalMemoryBytes), countStyle: .memory)
                )
                hardwareItem(
                    title: "Est. Bandwidth",
                    value: "\(Int(hardwareProfile.memoryBandwidthGBPerSecond)) GB/s"
                )
                if let workingSet = hardwareProfile.recommendedMaxWorkingSetBytes {
                    hardwareItem(
                        title: "Metal Working Set",
                        value: ByteCountFormatter.string(fromByteCount: Int64(workingSet), countStyle: .memory)
                    )
                }
                if let cores = hardwareProfile.performanceCoreCount {
                    hardwareItem(title: "P-Cores", value: "\(cores)")
                }
                hardwareItem(title: "Active Profile", value: localizedString(String.LocalizationValue(performanceProfile.displayTitle), locale: locale))
                #if DEBUG
                hardwareItem(title: "Build", value: "Debug (-Onone)")
                #else
                hardwareItem(title: "Build", value: "Release (-O)")
                #endif
            }
            if let benchmarkProgressText {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(benchmarkProgressText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.large)
    }

    private func hardwareItem(title: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    private var benchmarkComparisonCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Label("Benchmark History", systemImage: "chart.bar.xaxis")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    metricPicker
                        .frame(maxWidth: 320)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Label("Benchmark History", systemImage: "chart.bar.xaxis")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    metricPicker
                }
            }

            if entries.isEmpty {
                ContentUnavailableView(
                    "No Benchmarks Recorded",
                    systemImage: "gauge.with.dots.needle.67percent",
                    description: Text("Run a deterministic benchmark on a loaded model to compare decode speed, prefill throughput, TTFT, and peak GPU memory across models and profiles.")
                )
                .frame(maxWidth: .infinity, minHeight: 160)
            } else {
                let recent = Array(entries.prefix(12).reversed())
                let chartPoints: [(label: String, value: Double)] = recent.enumerated().compactMap { index, entry in
                    guard let value = metricValue(for: entry) else { return nil }
                    return (label: "#\(index + 1) \(shortLabel(for: entry))", value: value)
                }
                Chart(Array(recent.enumerated()), id: \.element.id) { index, entry in
                    if let yValue = metricValue(for: entry) {
                        BarMark(
                            x: .value("Run", "#\(index + 1) \(shortLabel(for: entry))"),
                            y: .value(selectedMetric.title, yValue)
                        )
                        .foregroundStyle(LocalMLXTheme.accent.gradient)
                        .cornerRadius(4)
                    }
                }
                .frame(height: 190)
                .accessibilityLabel("Benchmark History")
                .accessibilityChartDescriptor(
                    BenchmarkChartDescriptor(
                        metricTitle: localizedString(String.LocalizationValue(selectedMetric.rawValue)),
                        points: chartPoints
                    )
                )

                Divider()

                ForEach(entries.prefix(10)) { entry in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.modelName)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                            HStack(spacing: 6) {
                                if let profile = entry.performanceProfile {
                                    Text(LocalizedStringKey(profile.displayTitle))
                                }
                                if let isDebug = entry.isDebugBuild {
                                    Text(isDebug ? "Debug" : "Release")
                                }
                                if let isWarm = entry.isWarmRun {
                                    Text(isWarm ? "Warm" : "Cold")
                                }
                                if let thermal = entry.thermalState {
                                    Text(localizedString(String.LocalizationValue(thermal), locale: locale))
                                }
                                Text(entry.completedAt, format: .dateTime.month().day().hour().minute())
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                        Spacer()
                        HStack(spacing: 12) {
                            if let gen = entry.generationTokensPerSecond {
                                Text("\(gen, format: .number.precision(.fractionLength(1))) tok/s")
                                    .fontWeight(.semibold)
                            }
                            if let ttft = entry.timeToFirstToken {
                                Text("TTFT \(ttft, format: .number.precision(.fractionLength(2))) s")
                                    .foregroundStyle(.secondary)
                            }
                            if let peak = entry.peakMemoryBytes {
                                Text(ByteCountFormatter.string(fromByteCount: Int64(peak), countStyle: .memory))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .font(.caption2.monospacedDigit())
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .padding(14)
        .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.large)
    }

    private var metricPicker: some View {
        Picker("Benchmark Metric", selection: $selectedMetric) {
            ForEach(ComparisonMetric.allCases) { metric in
                Text(metric.title).tag(metric)
            }
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .accessibilityLabel("Benchmark Metric")
    }

    private func metricValue(for entry: BenchmarkHistoryEntry) -> Double? {
        switch selectedMetric {
        case .decodeTPS:
            return entry.generationTokensPerSecond
        case .prefillTPS:
            return entry.prefillTokensPerSecond
        case .ttftMs:
            return entry.timeToFirstToken.map { $0 * 1_000 }
        }
    }

    private func shortLabel(for entry: BenchmarkHistoryEntry) -> String {
        let base = entry.modelName.split(separator: "/").last.map(String.init) ?? entry.modelName
        let suffix = entry.performanceProfile?.rawValue.prefix(4) ?? ""
        return suffix.isEmpty ? String(base.prefix(14)) : "\(String(base.prefix(10))) (\(suffix))"
    }
}

@Observable
final class BenchmarkExportDocument: WritableDocument {
    static let writableContentTypes: [UTType] = [.json, .commaSeparatedText]

    var data: Data

    init(data: Data) {
        self.data = data
    }

    nonisolated func writer(configuration: sending WriteConfiguration) -> sending FileWrapperDocumentWriter<Data> {
        FileWrapperDocumentWriter(configuration) { data, _ in
            FileWrapper(regularFileWithContents: data)
        }
    }

    @MainActor
    func snapshot(contentType: UTType) async throws -> sending Data {
        data
    }
}

#Preview("Performance & Telemetry") {
    let samples = (0..<12).map { index in
        ThroughputSample(
            index: index,
            tokensPerSecond: 68 + Double((index * 7) % 18)
        )
    }
    PerformanceDashboardSheet(
        throughputSamples: samples,
        currentTokensPerSecond: 81.4,
        contextTokenCount: 1_420,
        maxContextTokens: 32_768,
        memorySnapshot: MLXMemorySnapshot(
            activeBytes: 4_100_000_000,
            cacheBytes: 512_000_000,
            peakBytes: 4_850_000_000,
            recommendedMaxBytes: 18_000_000_000,
            modelBytes: 2_900_000_000
        ),
        hardwareProfile: .current,
        performanceProfile: .automatic,
        lastMetrics: GenerationMetrics(
            timeToFirstToken: 0.14,
            generatedTokenCount: 192,
            generationDuration: 2.36,
            tokenCountSource: .model,
            promptTokenCount: 384,
            cachedPromptTokenCount: 256,
            promptDuration: 0.11,
            peakMemoryBytes: 4_850_000_000
        ),
        loadDuration: 0.92,
        thermalState: .nominal,
        canRunBenchmark: false,
        isBenchmarking: false,
        onRunBenchmark: nil,
        previewEntries: [
            BenchmarkHistoryEntry(
                result: ModelBenchmarkResult(
                    modelName: "mlx-community/Qwen3-0.6B-4bit",
                    timeToFirstToken: 0.09,
                    prefillTokensPerSecond: 1_920,
                    generationTokensPerSecond: 148.2,
                    promptTokenCount: 128,
                    generatedTokenCount: 192,
                    modelMemoryBytes: 420_000_000,
                    peakMemoryBytes: 640_000_000,
                    speculativeAcceptanceRate: nil,
                    completedAt: .now,
                    performanceProfile: .balanced,
                    loadDuration: 0.35,
                    totalDuration: 1.40,
                    isWarmRun: true,
                    thermalStateLabel: "Nominal"
                )
            ),
            BenchmarkHistoryEntry(
                result: ModelBenchmarkResult(
                    modelName: "mlx-community/Qwen3-4B-4bit",
                    timeToFirstToken: 0.14,
                    prefillTokensPerSecond: 1_240,
                    generationTokensPerSecond: 81.4,
                    promptTokenCount: 384,
                    generatedTokenCount: 192,
                    modelMemoryBytes: 2_900_000_000,
                    peakMemoryBytes: 4_850_000_000,
                    speculativeAcceptanceRate: nil,
                    completedAt: .now.addingTimeInterval(-300),
                    performanceProfile: .maxPerformance,
                    loadDuration: 0.92,
                    totalDuration: 2.50,
                    isWarmRun: true,
                    thermalStateLabel: "Nominal"
                )
            ),
        ]
    )
}

/// VoiceOver description of the benchmark history chart, one readable value per run.
private struct BenchmarkChartDescriptor: AXChartDescriptorRepresentable {
    let metricTitle: String
    let points: [(label: String, value: Double)]

    func makeChartDescriptor() -> AXChartDescriptor {
        let values = points.map(\.value)
        let lower = min(values.min() ?? 0, 0)
        let upper = max(values.max() ?? 0, lower + 1)
        let xAxis = AXCategoricalDataAxisDescriptor(
            title: localizedString("Run"),
            categoryOrder: points.map(\.label)
        )
        let yAxis = AXNumericDataAxisDescriptor(
            title: metricTitle,
            range: lower...upper,
            gridlinePositions: []
        ) { value in
            value.formatted(.number.precision(.fractionLength(1)))
        }
        let series = AXDataSeriesDescriptor(
            name: metricTitle,
            isContinuous: false,
            dataPoints: points.map { AXDataPoint(x: $0.label, y: $0.value) }
        )
        return AXChartDescriptor(
            title: localizedString("Benchmark History"),
            summary: nil,
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [series]
        )
    }
}
