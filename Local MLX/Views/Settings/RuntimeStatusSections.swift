import SwiftUI

/// What is loaded right now and how much memory the runtime holds, refreshed while visible.
struct RuntimeStatusSections: View {
    let viewModel: LocalChatViewModel
    private let monitor = PlatformRuntimeMonitor.shared

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
                LabeledContent("Device Memory") {
                    Text(verbatim: viewModel.memoryReading.summary)
                        .font(LocalMLXTheme.Typography.readout)
                }
                MemoryGauge(scale: MemoryScale(viewModel.memoryReading), size: .scale)
                    // The limit tick is taller than the bar.
                    .padding(.vertical, LocalMLXTheme.Spacing.xs)
                MemoryLegend(reading: viewModel.memoryReading)
            }

            if let snapshot = viewModel.gpuMemorySnapshot {
                if let limit = snapshot.recommendedMaxBytes, limit > 0 {
                    LabeledContent("GPU Memory") {
                        Text("\(memory(snapshot.totalResidentBytes)) of \(memory(limit))")
                            .monospacedDigit()
                    }
                }
                row("In Use", bytes: snapshot.activeBytes)
                row("Reusable Cache", bytes: snapshot.cacheBytes)
                row("Peak", bytes: snapshot.peakBytes)
                if let modelBytes = snapshot.modelBytes {
                    row("Model Weights", bytes: modelBytes)
                }
                Button("Free GPU Cache", systemImage: "arrow.3.trianglepath") {
                    Task { await viewModel.freeGPUCache() }
                }
                .disabled(viewModel.isBusy || snapshot.cacheBytes == 0)
            } else {
                Text("Reading memory…")
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
            }
        } header: {
            Text("Live Memory")
        } footer: {
            Text("The cache is memory MLX keeps to answer faster. Freeing it unloads nothing.")
        }
        .task {
            while !Task.isCancelled {
                await viewModel.refreshMemorySnapshot()
                try? await Task.sleep(for: .seconds(2))
            }
        }

        Section("Loaded Model") {
            if let name = viewModel.loadedModelName, viewModel.loadedModelID != nil {
                HStack(spacing: LocalMLXTheme.Spacing.md) {
                    ModelFamilyIcon(repositoryID: name, size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: name)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if !facts.isEmpty {
                            Text(verbatim: facts)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                        }
                    }
                    Spacer(minLength: 4)
                    Button("Unload") {
                        Task { _ = await viewModel.unloadModel() }
                    }
                    .disabled(viewModel.isBusy)
                }
            } else {
                Text("No model is loaded. Choose one in Chat.")
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
            }
            LabeledContent {
                Text(thermalTitle)
                    .foregroundStyle(monitor.isThermallyConstrained ? AnyShapeStyle(LocalMLXTheme.warningTint) : AnyShapeStyle(LocalMLXTheme.Ink.secondary))
            } label: {
                Label("Thermal State", systemImage: "thermometer.medium")
                    .labelStyle(.settingsRow)
            }
        }
    }

    private func row(_ title: LocalizedStringKey, bytes: Int) -> some View {
        LabeledContent(title) {
            Text(memory(bytes))
                .monospacedDigit()
        }
    }

    private func memory(_ bytes: Int) -> String {
        formattedBytes(Int64(bytes), style: .memory)
    }

    private var facts: String {
        var parts: [String] = []
        if let duration = viewModel.lastModelLoadDuration {
            let seconds = duration.formatted(.number.precision(.fractionLength(1)))
            parts.append(localizedString("Loaded in \(seconds) s"))
        }
        if let speed = viewModel.liveTokensPerSecond {
            parts.append("\(speed.formatted(.number.precision(.fractionLength(1)))) tok/s")
        }
        return parts.joined(separator: " · ")
    }

    private var thermalTitle: LocalizedStringKey {
        switch monitor.thermalState {
        case .nominal: "Normal"
        case .fair: "Warm"
        case .serious: "Hot, generation slowed"
        case .critical: "Critical, generation slowed"
        @unknown default: "Unknown"
        }
    }
}
