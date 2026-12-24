import SwiftUI

struct ModelComparisonView: View {
    let library: LocalModelLibrary
    let chatViewModel: LocalChatViewModel
    let generationSettings: GenerationSettingsStore
    @Bindable var comparisonModel: ModelComparisonViewModel
    let onOpenDiscover: () -> Void
    let onOpenChat: () -> Void

    @Environment(\.locale) private var locale

    @State private var gridWidth: CGFloat = 0

    private var modelAID: UUID? { comparisonModel.modelAID }
    private var modelBID: UUID? { comparisonModel.modelBID }
    private var prompt: String { comparisonModel.prompt }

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
                    .padding(.horizontal, LocalMLXTheme.Spacing.lg)
                    .padding(.vertical, LocalMLXTheme.Spacing.xl)
                    .frame(maxWidth: LocalMLXTheme.wideContentWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                .scrollEdgeEffectStyle(.soft, for: .top)
            }
        }
        .background(LocalMLXTheme.canvasBackground)
        .localizedNavigationTitle("Compare Models")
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

        return ScrollView {
            LocalMLXEmptyState(
                title: title,
                message: "Compare answers, latency, and throughput side by side across two local models or quantizations (e.g., 4-bit vs. 8-bit)."
            ) {
                Button(action: onOpenDiscover) {
                    Label("Discover Models", systemImage: "globe")
                }
                .buttonStyle(.borderedProminent)
                .tint(LocalMLXTheme.accent)
            }
            .containerRelativeFrame(.vertical, alignment: .center)
        }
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
                    modelPicker(title: "Model A", selection: $comparisonModel.modelAID)
                    modelPicker(title: "Model B", selection: $comparisonModel.modelBID)
                }

                VStack(alignment: .leading, spacing: 10) {
                    modelPicker(title: "Model A", selection: $comparisonModel.modelAID)
                    modelPicker(title: "Model B", selection: $comparisonModel.modelBID)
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
    }

    private var promptField: some View {
        TextField("Enter a prompt to test on both models…", text: $comparisonModel.prompt, axis: .vertical)
            .lineLimit(1...4)
            .textFieldStyle(.plain)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(LocalMLXTheme.subtleFill, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.large, style: .continuous))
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
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(LocalMLXTheme.accent)
            .disabled(!canRun)
        }
    }

    private func modelPicker(title: LocalizedStringKey, selection: Binding<UUID?>) -> some View {
        LabeledContent(title) {
            Picker(title, selection: selection) {
                ForEach(library.models) { model in
                    // The publisher prefix only wraps the row.
                    Text(model.name.split(separator: "/").last.map(String.init) ?? model.name).tag(Optional(model.id))
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(isRunningComparison)
    }

    private var comparisonGrid: some View {
        // AnyLayout keeps each card's state when the window crosses the two-column width.
        let layout = gridWidth >= 640
            ? AnyLayout(HStackLayout(alignment: .top, spacing: LocalMLXTheme.Spacing.lg))
            : AnyLayout(VStackLayout(spacing: LocalMLXTheme.Spacing.lg))

        return layout {
            resultCard(title: modelA?.name ?? "Model A", slot: "A", result: resultA, isFaster: fasterSlot == "A")
            resultCard(title: modelB?.name ?? "Model B", slot: "B", result: resultB, isFaster: fasterSlot == "B")
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            gridWidth = width
        }
    }

    private func resultCard(
        title: String,
        slot: String,
        result: ComparisonSlotResult,
        isFaster: Bool
    ) -> some View {
        ComparisonResultCard(
            title: title,
            slot: slot,
            result: result,
            isFaster: isFaster,
            onRetry: canRun ? { startComparison() } : nil,
            onContinueInChat: chatViewModel.isBusy || isRunningComparison ? nil : {
                let prompt = comparisonModel.answeredPrompt
                Task {
                    if await chatViewModel.adoptExchange(prompt: prompt, reply: result.text, modelName: title) {
                        onOpenChat()
                    }
                }
            }
        )
    }

    private func seedDefaultSelections() {
        guard !library.models.isEmpty else { return }
        if modelAID == nil || !library.models.contains(where: { $0.id == modelAID }) {
            comparisonModel.modelAID = library.selectedModelID ?? library.models.first?.id
        }
        if modelBID == nil || !library.models.contains(where: { $0.id == modelBID }) {
            comparisonModel.modelBID = library.models.first(where: { $0.id != modelAID })?.id ?? library.models.first?.id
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
