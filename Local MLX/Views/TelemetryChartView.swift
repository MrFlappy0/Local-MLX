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

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Live Telemetry", systemImage: "waveform.path.ecg")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(hardwareProfile.chipFamily)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            if !throughputSamples.isEmpty || currentTokensPerSecond != nil {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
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
                    }
                }
            }

            if let contextTokenCount {
                let budget = max(maxContextTokens ?? 8_192, contextTokenCount)
                let ratio = min(max(Double(contextTokenCount) / Double(budget), 0), 1)
                let barColor: Color = ratio >= 0.90 ? .red : (ratio >= 0.75 ? .orange : LocalMLXTheme.accent)

                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("Context Window")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(contextTokenCount.formatted()) / \(budget.formatted())")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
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
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .localMLXSurface(cornerRadius: 14)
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
