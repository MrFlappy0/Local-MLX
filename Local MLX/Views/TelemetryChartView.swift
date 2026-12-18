import Charts
import Observation
import SwiftUI
import UniformTypeIdentifiers

nonisolated struct ThroughputSample: Identifiable, Equatable, Sendable {
    let id = UUID()
    let index: Int
    let tokensPerSecond: Double
}

struct TelemetryChartView: View {
    let throughputSamples: [ThroughputSample]
    let currentTokensPerSecond: Double?
    let contextTokenCount: Int?
    let maxContextTokens: Int?
    let memorySnapshot: MLXMemorySnapshot?
    let hardwareProfile: AppleSiliconHardwareProfile
    var performanceProfile: MLXPerformanceProfile? = nil
    var lastMetrics: GenerationMetrics? = nil
    var loadDuration: TimeInterval? = nil
    var thermalState: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState
    var onOpenDashboard: (() -> Void)? = nil

    @Environment(\.locale) private var locale

    private var averageTokensPerSecond: Double? {
        let valid = throughputSamples.map(\.tokensPerSecond).filter { $0.isFinite && $0 > 0 }
        guard !valid.isEmpty else { return lastMetrics?.tokensPerSecond }
        return valid.reduce(0, +) / Double(valid.count)
    }

    private var peakTokensPerSecond: Double? {
        throughputSamples.map(\.tokensPerSecond).filter { $0.isFinite && $0 > 0 }.max()
            ?? lastMetrics?.tokensPerSecond
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    Label("Live Telemetry", systemImage: "waveform.path.ecg")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    thermalBadge
                    Text(hardwareProfile.chipFamily)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Label("Live Telemetry", systemImage: "waveform.path.ecg")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        thermalBadge
                        Text(hardwareProfile.chipFamily)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if let performanceProfile {
                HStack(spacing: 6) {
                    Image(systemName: "gauge.with.dots.needle.67percent")
                        .font(.caption2)
                        .foregroundStyle(LocalMLXTheme.accent)
                    Text(LocalizedStringKey(performanceProfile.displayTitle))
                        .font(.caption2.weight(.medium))
                    if performanceProfile == .automatic {
                        Text("(\(localizedString(String.LocalizationValue(performanceProfile.resolved(thermalState: thermalState, hardware: hardwareProfile).displayTitle), locale: locale)))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let lastMetrics {
                        HStack(spacing: 6) {
                            if !lastMetrics.isSustainedMeasurement {
                                Text("Short Burst")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                            Text(lastMetrics.usesEstimatedTokenCount ? "Estimated" : "Measured")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(lastMetrics.usesEstimatedTokenCount ? .orange : .secondary)
                        }
                    }
                }
            }

            if !throughputSamples.isEmpty || currentTokensPerSecond != nil {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Decode Speed")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let tps = currentTokensPerSecond ?? throughputSamples.last?.tokensPerSecond {
                            Text("\(tps, format: .number.precision(.fractionLength(1))) tok/s")
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundStyle(LocalMLXTheme.accent)
                        }
                    }

                    if averageTokensPerSecond != nil || peakTokensPerSecond != nil {
                        HStack(spacing: 12) {
                            if let avg = averageTokensPerSecond {
                                Text("Avg \(avg, format: .number.precision(.fractionLength(1)))")
                            }
                            if let peak = peakTokensPerSecond {
                                Text("Peak \(peak, format: .number.precision(.fractionLength(1)))")
                            }
                            Spacer()
                        }
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                    }

                    if throughputSamples.count >= 2 {
                        Chart(throughputSamples) { sample in
                            AreaMark(
                                x: .value("Tick", sample.index),
                                y: .value("tok/s", sample.tokensPerSecond)
                            )
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [LocalMLXTheme.accent.opacity(0.28), LocalMLXTheme.accent.opacity(0.02)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .interpolationMethod(.catmullRom)

                            LineMark(
                                x: .value("Tick", sample.index),
                                y: .value("tok/s", sample.tokensPerSecond)
                            )
                            .foregroundStyle(LocalMLXTheme.accent)
                            .lineStyle(StrokeStyle(lineWidth: 2))
                            .interpolationMethod(.catmullRom)
                        }
                        .chartXAxis(.hidden)
                        .chartYAxis(.hidden)
                        .frame(height: 54)
                        .accessibilityLabel("Decode Speed")
                        .accessibilityChartDescriptor(ThroughputChartDescriptor(samples: throughputSamples))
                        .accessibilityValue(
                            (currentTokensPerSecond ?? throughputSamples.last?.tokensPerSecond).map {
                                "\($0.formatted(.number.precision(.fractionLength(1)).locale(locale))) tok/s"
                            } ?? ""
                        )
                    }
                }
            }

            if lastMetrics != nil || loadDuration != nil {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8) {
                    if let ttft = lastMetrics?.timeToFirstToken {
                        compactStat(label: "TTFT", value: "\(ttft.formatted(.number.precision(.fractionLength(2)))) s")
                    }
                    if let prefill = lastMetrics?.promptTokensPerSecond {
                        compactStat(label: "Prefill", value: "\(prefill.formatted(.number.precision(.fractionLength(0)))) tok/s")
                    }
                    if let generated = lastMetrics?.generatedTokenCount, generated > 0 {
                        compactStat(label: "Generated", value: "\(generated.formatted()) tok")
                    }
                    if let loadDuration {
                        compactStat(label: "Load Time", value: "\(loadDuration.formatted(.number.precision(.fractionLength(2)))) s")
                    }
                    if let genDuration = lastMetrics?.generationDuration, genDuration > 0 {
                        compactStat(label: "Gen Time", value: "\(genDuration.formatted(.number.precision(.fractionLength(2)))) s")
                    }
                }
            }

            if let contextTokenCount {
                let budget = max(maxContextTokens ?? 8_192, contextTokenCount)
                let ratio = min(max(Double(contextTokenCount) / Double(budget), 0), 1)
                let barColor: Color = ratio >= 0.90 ? .red : (ratio >= 0.75 ? .orange : LocalMLXTheme.accent)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text("Context Window")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if ratio >= 0.75 {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(barColor)
                                .accessibilityHidden(true)
                        }
                        Text("\(contextTokenCount.formatted()) / \(budget.formatted()) (\(Int((ratio * 100).rounded()))%)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(ratio >= 0.90 ? .red : .secondary)
                    }

                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.primary.opacity(0.08))
                            Capsule()
                                .fill(barColor)
                                .frame(width: max(4, proxy.size.width * ratio))
                        }
                    }
                    .frame(height: 7)
                }
                .accessibilityElement(children: .combine)
            }

            if let snapshot = memorySnapshot {
                let totalBudget = max(
                    snapshot.recommendedMaxBytes ?? Int(hardwareProfile.physicalMemoryBytes),
                    snapshot.activeBytes + snapshot.cacheBytes,
                    1
                )
                let weightsOrActive = max(snapshot.modelBytes ?? snapshot.activeBytes, 0)
                let kvOrCache = max(snapshot.cacheBytes, 0)
                let weightsRatio = min(Double(weightsOrActive) / Double(totalBudget), 1)
                let cacheRatio = min(Double(kvOrCache) / Double(totalBudget), max(0, 1 - weightsRatio))

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Unified memory")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(
                            "\(ByteCountFormatter.string(fromByteCount: Int64(snapshot.totalResidentBytes), countStyle: .memory)) / \(ByteCountFormatter.string(fromByteCount: Int64(totalBudget), countStyle: .memory))"
                        )
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                    }

                    GeometryReader { proxy in
                        HStack(spacing: 1) {
                            Rectangle()
                                .fill(LocalMLXTheme.accent)
                                .frame(width: max(0, proxy.size.width * weightsRatio))
                            Rectangle()
                                .fill(.orange.opacity(0.85))
                                .frame(width: max(0, proxy.size.width * cacheRatio))
                            Spacer(minLength: 0)
                        }
                        .background(Color.primary.opacity(0.08))
                        .clipShape(Capsule())
                    }
                    .frame(height: 8)

                    HStack(spacing: 10) {
                        legendDot(color: LocalMLXTheme.accent, label: "Weights")
                        legendDot(color: .orange.opacity(0.85), label: "KV / Cache")
                        legendDot(color: Color.primary.opacity(0.18), label: "Free")
                        Spacer()
                        if snapshot.peakBytes > 0 {
                            Text("Peak \(ByteCountFormatter.string(fromByteCount: Int64(snapshot.peakBytes), countStyle: .memory))")
                                .monospacedDigit()
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }

            if let onOpenDashboard {
                Button(action: onOpenDashboard) {
                    Label("Performance Dashboard", systemImage: "chart.xyaxis.line")
                        .frame(maxWidth: .infinity)
                }
                .localMLXGlassButton()
                .controlSize(.small)
            }
        }
        .padding(14)
        .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.large)
    }

    private var thermalBadge: some View {
        let info: (label: String, symbol: String, color: Color) = {
            switch thermalState {
            case .nominal: return (localizedString("Nominal", locale: locale), "thermometer.low", .green)
            case .fair: return (localizedString("Fair", locale: locale), "thermometer.medium", .blue)
            case .serious: return (localizedString("Serious", locale: locale), "thermometer.high", .orange)
            case .critical: return (localizedString("Critical", locale: locale), "flame.fill", .red)
            @unknown default: return (localizedString("Unknown", locale: locale), "thermometer", .secondary)
            }
        }()
        return Label(info.label, systemImage: info.symbol)
            .font(.caption2.weight(.medium))
            .foregroundStyle(info.color)
            .accessibilityLabel(localizedString("Thermal status: \(info.label)", locale: locale))
    }

    private func compactStat(label: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.monospacedDigit().weight(.medium))
        }
    }

    private func legendDot(color: Color, label: LocalizedStringKey) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(label)
        }
    }
}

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
            .navigationTitle("Performance & Telemetry")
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
                        metricTitle: String(localized: String.LocalizationValue(selectedMetric.rawValue)),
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

/// VoiceOver description of the live decode-speed chart: each sample is readable, not only the latest value.
private struct ThroughputChartDescriptor: AXChartDescriptorRepresentable {
    let samples: [ThroughputSample]

    func makeChartDescriptor() -> AXChartDescriptor {
        let speeds = samples.map(\.tokensPerSecond)
        let lower = min(speeds.min() ?? 0, 0)
        let upper = max(speeds.max() ?? 0, lower + 1)
        let xAxis = AXNumericDataAxisDescriptor(
            title: String(localized: "Tick"),
            range: 0...Double(max(samples.count - 1, 1)),
            gridlinePositions: []
        ) { value in
            String(Int(value.rounded()))
        }
        let yAxis = AXNumericDataAxisDescriptor(
            title: String(localized: "Tokens per second"),
            range: lower...upper,
            gridlinePositions: []
        ) { value in
            value.formatted(.number.precision(.fractionLength(1)))
        }
        let series = AXDataSeriesDescriptor(
            name: String(localized: "Decode Speed"),
            isContinuous: true,
            dataPoints: samples.map { AXDataPoint(x: Double($0.index), y: $0.tokensPerSecond) }
        )
        return AXChartDescriptor(
            title: String(localized: "Decode Speed"),
            summary: nil,
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [series]
        )
    }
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
            title: String(localized: "Run"),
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
            title: String(localized: "Benchmark History"),
            summary: nil,
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [series]
        )
    }
}
