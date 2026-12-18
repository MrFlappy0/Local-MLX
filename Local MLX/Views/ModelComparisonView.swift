import SwiftUI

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
    @State private var comparisonModel = ModelComparisonViewModel()

    private var isRunningComparison: Bool { comparisonModel.isRunningComparison }
    private var resultA: ComparisonSlotResult { comparisonModel.resultA }
    private var resultB: ComparisonSlotResult { comparisonModel.resultB }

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
                    VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.lg) {
                        LocalMLXPageHeader(
                            "Compare Models",
                            subtitle: "Run the same prompt sequentially across two installed models and inspect responses, latency, and throughput side by side."
                        )

                        controlsCard
                        noticesSection
                        comparisonGrid
                    }
                    .padding(24)
                    .frame(maxWidth: LocalMLXTheme.wideContentWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                .scrollEdgeEffectStyle(.soft, for: .top)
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
            comparisonModel.cancel()
        }
    }

    private var insufficientModelsState: some View {
        let title: LocalizedStringKey = library.models.isEmpty
            ? "Install at least two models to compare"
            : "Install one more model to compare"

        return ContentUnavailableView {
            Label(title, systemImage: "rectangle.split.2x1")
        } description: {
            Text("Compare answers, latency, and throughput side by side across two local models or quantizations (e.g., 4-bit vs. 8-bit).")
        } actions: {
            Button(action: onOpenDiscover) {
                Label("Browse Hugging Face", systemImage: "globe")
            }
            .buttonStyle(.borderedProminent)
            .tint(LocalMLXTheme.accent)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var noticesSection: some View {
        if chatViewModel.isBusy && !isRunningComparison {
            LocalMLXInlineNotice(
                tone: .info,
                message: localizedString("Chat is currently busy. Comparison starts once the active model operation completes.", locale: locale)
            )
        } else if let modelAID, modelAID == modelBID {
            LocalMLXInlineNotice(
                tone: .info,
                message: localizedString("Model A and Model B point to the same installed model. Pick a second model or quantization to compare differences.", locale: locale)
            )
        }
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

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    promptField
                    runOrStopButton
                }
                VStack(alignment: .trailing, spacing: 10) {
                    promptField
                    runOrStopButton
                }
            }

            Text("Models run sequentially on unified memory to keep GPU peak usage within safe limits.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .localMLXSurface(cornerRadius: LocalMLXTheme.cardCornerRadius)
    }

    private var promptField: some View {
        TextField("Enter a prompt to test on both models…", text: $prompt, axis: .vertical)
            .lineLimit(1...4)
            .textFieldStyle(.plain)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .localMLXGlass(in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.composer, style: .continuous), interactive: true)
            .disabled(isRunningComparison)
            .onSubmit {
                if canRun { startComparison() }
            }
    }

    @ViewBuilder
    private var runOrStopButton: some View {
        if isRunningComparison {
            Button(role: .destructive) {
                comparisonModel.cancel()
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

    private func modelPicker(title: LocalizedStringKey, selection: Binding<UUID?>) -> some View {
        LabeledContent(title) {
            Picker(title, selection: selection) {
                ForEach(library.models) { model in
                    Text(model.name).tag(Optional(model.id))
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
        }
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
                    .frame(width: 24, height: 24)
                    .background(LocalMLXTheme.accentWash, in: Circle())

                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer()

                if isFaster {
                    LocalMLXStatusPill(
                        title: "Faster",
                        symbol: "bolt.fill",
                        tint: LocalMLXTheme.successTint
                    )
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
                LocalMLXInlineNotice(
                    tone: .warning,
                    message: errorMessage,
                    actionTitle: canRun ? "Retry" : nil,
                    onAction: canRun ? { startComparison() } : nil
                )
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

    /// One headline number (speed) with the supporting figures in a quiet caption line.
    private func metricsSummary(_ metrics: GenerationMetrics, peakOverride: Int?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            if let tps = metrics.tokensPerSecond {
                VStack(alignment: .leading, spacing: 0) {
                    Text(tps.formatted(.number.precision(.fractionLength(1)).locale(locale)))
                        .font(.title2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(LocalMLXTheme.accent)
                    Text("tok/s")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }

            LocalMLXFlowLayout(spacing: 12, lineSpacing: 4) {
                if let ttft = metrics.timeToFirstToken {
                    Text("TTFT \(ttft.formatted(.number.precision(.fractionLength(2)).locale(locale))) s")
                }
                if let count = metrics.generatedTokenCount {
                    Text("\(count) tok")
                }
                if let peak = metrics.peakMemoryBytes ?? peakOverride {
                    Text(ByteCountFormatter.string(fromByteCount: Int64(peak), countStyle: .memory))
                }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)

            Spacer(minLength: 0)

            Image(systemName: metrics.usesEstimatedTokenCount ? "sparkles" : "checkmark.seal")
                .font(.caption)
                .foregroundStyle(metrics.usesEstimatedTokenCount ? LocalMLXTheme.warningTint : .secondary)
                .help(metrics.usesEstimatedTokenCount
                    ? localizedString("Estimated", locale: locale)
                    : localizedString("Measured", locale: locale))
                .accessibilityLabel(metrics.usesEstimatedTokenCount
                    ? localizedString("Estimated", locale: locale)
                    : localizedString("Measured", locale: locale))
        }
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
        comparisonModel.startComparison(
            modelA: targetA,
            modelB: targetB,
            prompt: prompt,
            library: library,
            chatViewModel: chatViewModel,
            settings: generationSettings.settings,
            queuedStatus: localizedString("Queued…", locale: locale),
            loadingStatus: localizedString("Loading Model", locale: locale),
            generatingStatus: localizedString("Generating", locale: locale),
            cancelledStatus: localizedString("Cancelled", locale: locale)
        )
    }
}
