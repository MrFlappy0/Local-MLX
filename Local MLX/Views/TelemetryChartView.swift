import Charts
import SwiftUI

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
                        .background(LocalMLXTheme.subtleFill)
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
