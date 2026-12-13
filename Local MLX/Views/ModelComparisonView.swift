import SwiftUI

private struct ComparisonSlotResult: Equatable {
    var text = ""
    var reasoning = ""
    var statusText = ""
    var isRunning = false
    var errorMessage: String?
    var metrics: GenerationMetrics?
    var peakMemoryBytes: Int?
}

struct ModelComparisonView: View {
    let library: LocalModelLibrary
    let chatViewModel: LocalChatViewModel
    let generationSettings: GenerationSettingsStore
    let onOpenDiscover: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.locale) private var locale

    @State private var modelAID: UUID?
    @State private var modelBID: UUID?
    @State private var prompt = ""
    @State private var isRunningComparison = false
    @State private var resultA = ComparisonSlotResult()
    @State private var resultB = ComparisonSlotResult()
    @State private var comparisonTask: Task<Void, Never>?

    private var modelA: LocalModel? {
        guard let modelAID else { return nil }
        return library.models.first(where: { $0.id == modelAID })
    }

    private var modelB: LocalModel? {
        guard let modelBID else { return nil }
        return library.models.first(where: { $0.id == modelBID })
    }

    private var canRun: Bool {
        !isRunningComparison
            && !chatViewModel.isBusy
            && modelA != nil
            && modelB != nil
            && !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var fasterSlot: String? {
        guard !isRunningComparison,
              let tpsA = resultA.metrics?.tokensPerSecond,
              let tpsB = resultB.metrics?.tokensPerSecond,
              tpsA > 0, tpsB > 0
        else { return nil }
        if abs(tpsA - tpsB) < 0.2 { return nil }
        return tpsA > tpsB ? "A" : "B"
    }

    var body: some View {
        Group {
            if library.models.count < 2 {
                insufficientModelsState
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        controlsCard
                        comparisonGrid
                    }
                    .padding(24)
                    .frame(maxWidth: 1_160, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .background(LocalMLXTheme.canvasBackground)
        .navigationTitle("Compare Models")
        .onAppear {
            seedDefaultSelections()
        }
        .onChange(of: library.models) { _, _ in
            seedDefaultSelections()
        }
        .onDisappear {
            comparisonTask?.cancel()
        }
    }

    private var insufficientModelsState: some View {
        VStack(spacing: 18) {
            Image(systemName: "rectangle.split.2x1")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(LocalMLXTheme.accent)
                .frame(width: 56, height: 56)
                .background(
                    LocalMLXTheme.accentWash,
                    in: RoundedRectangle(cornerRadius: LocalMLXTheme.mediumCornerRadius, style: .continuous)
                )

            VStack(spacing: 6) {
                Text("Install at least two models to compare")
                    .font(.title3.weight(.bold))
                    .multilineTextAlignment(.center)
                Text("Compare answers, latency, and throughput side by side across two local models or quantizations (e.g., 4-bit vs. 8-bit).")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button(action: onOpenDiscover) {
                Label("Browse Hugging Face", systemImage: "globe")
            }
            .buttonStyle(.borderedProminent)
            .tint(LocalMLXTheme.accent)
            .controlSize(.large)
        }
        .padding(28)
        .frame(maxWidth: 520)
        .localMLXSurface(cornerRadius: LocalMLXTheme.cardCornerRadius)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var controlsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    modelPicker(title: "Model A", selection: $modelAID)
                    modelPicker(title: "Model B", selection: $modelBID)
                }

                VStack(alignment: .leading, spacing: 10) {
                    modelPicker(title: "Model A", selection: $modelAID)
                    modelPicker(title: "Model B", selection: $modelBID)
                }
            }

            HStack(spacing: 10) {
                TextField("Enter a prompt to test on both models…", text: $prompt, axis: .vertical)
                    .lineLimit(1...4)
                    .textFieldStyle(.roundedBorder)
                    .disabled(isRunningComparison)
                    .onSubmit {
                        if canRun { startComparison() }
                    }

                if isRunningComparison {
                    Button(role: .destructive) {
                        comparisonTask?.cancel()
                    } label: {
                        Label("Stop", systemImage: "stop.fill")
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button(action: startComparison) {
                        Label("Run Comparison", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(LocalMLXTheme.accent)
                    .disabled(!canRun)
                }
            }

            Text("Models run sequentially on unified memory to keep GPU peak usage safe.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .localMLXSurface(cornerRadius: LocalMLXTheme.cardCornerRadius)
    }

    private func modelPicker(title: LocalizedStringKey, selection: Binding<UUID?>) -> some View {
        Picker(title, selection: selection) {
            ForEach(library.models) { model in
                Text(model.name).tag(Optional(model.id))
            }
        }
        .pickerStyle(.menu)
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(isRunningComparison)
    }

    @ViewBuilder
    private var comparisonGrid: some View {
        let useTwoColumns: Bool = {
            #if os(macOS)
            return true
            #else
            return horizontalSizeClass == .regular
            #endif
        }()

        if useTwoColumns {
            HStack(alignment: .top, spacing: 16) {
                resultCard(title: modelA?.name ?? "Model A", slot: "A", result: resultA, isFaster: fasterSlot == "A")
                resultCard(title: modelB?.name ?? "Model B", slot: "B", result: resultB, isFaster: fasterSlot == "B")
            }
        } else {
            VStack(spacing: 16) {
                resultCard(title: modelA?.name ?? "Model A", slot: "A", result: resultA, isFaster: fasterSlot == "A")
                resultCard(title: modelB?.name ?? "Model B", slot: "B", result: resultB, isFaster: fasterSlot == "B")
            }
        }
    }

    private func resultCard(
        title: String,
        slot: String,
        result: ComparisonSlotResult,
        isFaster: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(slot)
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(LocalMLXTheme.accent)
                    .frame(width: 22, height: 22)
                    .background(LocalMLXTheme.accentWash, in: Circle())

                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer()

                if isFaster {
                    Label("Faster", systemImage: "bolt.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.green.opacity(0.12), in: Capsule())
                } else if result.isRunning {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            if let metrics = result.metrics {
                metricsSummary(metrics, peakOverride: result.peakMemoryBytes)
            } else if !result.statusText.isEmpty {
                Text(result.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            if let errorMessage = result.errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.orange)
            } else if result.text.isEmpty && result.reasoning.isEmpty {
                Text(result.isRunning ? "Generating…" : "Run a prompt above to compare output and speed.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    if !result.reasoning.isEmpty {
                        DisclosureGroup("Thinking") {
                            MarkdownMessageView(text: result.reasoning, isStreaming: result.isRunning)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .padding(.top, 4)
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    }
                    if !result.text.isEmpty {
                        MarkdownMessageView(text: result.text, isStreaming: result.isRunning)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 220, alignment: .topLeading)
        .localMLXSurface(cornerRadius: LocalMLXTheme.cardCornerRadius)
    }

    private func metricsSummary(_ metrics: GenerationMetrics, peakOverride: Int?) -> some View {
        HStack(spacing: 12) {
            if let tps = metrics.tokensPerSecond {
                Label(
                    "\(tps.formatted(.number.precision(.fractionLength(1)).locale(locale))) tok/s",
                    systemImage: "bolt.fill"
                )
                .foregroundStyle(LocalMLXTheme.accent)
            }
            if let ttft = metrics.timeToFirstToken {
                Label(
                    "TTFT \(ttft.formatted(.number.precision(.fractionLength(2)).locale(locale))) s",
                    systemImage: "clock"
                )
            }
            if let count = metrics.generatedTokenCount {
                Label("\(count) tok", systemImage: "number")
            }
            if let peak = metrics.peakMemoryBytes ?? peakOverride {
                Label(
                    ByteCountFormatter.string(fromByteCount: Int64(peak), countStyle: .memory),
                    systemImage: "memorychip"
                )
            }
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
    }

    private func seedDefaultSelections() {
        guard !library.models.isEmpty else { return }
        if modelAID == nil || !library.models.contains(where: { $0.id == modelAID }) {
            modelAID = library.selectedModelID ?? library.models.first?.id
        }
        if modelBID == nil || !library.models.contains(where: { $0.id == modelBID }) {
            modelBID = library.models.first(where: { $0.id != modelAID })?.id ?? library.models.first?.id
        }
    }

    private func startComparison() {
        guard let targetA = modelA, let targetB = modelB else { return }
        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrompt.isEmpty else { return }

        let settings = generationSettings.settings
        resultA = ComparisonSlotResult(statusText: localizedString("Queued…", locale: locale))
        resultB = ComparisonSlotResult(statusText: localizedString("Queued…", locale: locale))
        isRunningComparison = true

        comparisonTask = Task { @MainActor in
            defer {
                isRunningComparison = false
                comparisonTask = nil
            }

            if chatViewModel.loadedModelID != nil {
                _ = await chatViewModel.unloadModel()
            }

            let engine = LocalChatEngine()

            await runSingleModel(
                targetA,
                prompt: trimmedPrompt,
                settings: settings,
                engine: engine,
                update: { resultA = $0 }
            )
            if Task.isCancelled { return }

            await runSingleModel(
                targetB,
                prompt: trimmedPrompt,
                settings: settings,
                engine: engine,
                update: { resultB = $0 }
            )
        }
    }

    private func runSingleModel(
        _ model: LocalModel,
        prompt: String,
        settings: GenerationSettings,
        engine: LocalChatEngine,
        update: (ComparisonSlotResult) -> Void
    ) async {
        var slot = ComparisonSlotResult(
            statusText: localizedString("Loading Model", locale: locale),
            isRunning: true
        )
        update(slot)

        do {
            let directoryURL = try await library.directoryURL(for: model)
            try await engine.load(
                from: directoryURL,
                kind: model.kind,
                performanceProfile: settings.performanceProfile
            )
            try Task.checkCancellation()
            slot.statusText = localizedString("Generating", locale: locale)
            update(slot)

            let stream = try await engine.streamResponse(to: prompt, settings: settings)
            for try await event in stream {
                try Task.checkCancellation()
                switch event {
                case .text(let chunk):
                    slot.text.append(chunk)
                    update(slot)
                case .reasoning(let thought):
                    slot.reasoning.append(thought)
                    update(slot)
                case .metrics(let metrics):
                    slot.metrics = metrics
                    update(slot)
                case .prefillProgress, .contextTokens:
                    break
                }
            }
            slot.peakMemoryBytes = await engine.memorySnapshot().peakBytes
            slot.isRunning = false
            slot.statusText = ""
            update(slot)
        } catch is CancellationError {
            slot.isRunning = false
            slot.statusText = localizedString("Cancelled", locale: locale)
            update(slot)
        } catch {
            slot.isRunning = false
            slot.errorMessage = error.localizedDescription
            update(slot)
        }

        _ = await engine.unload()
    }
}
