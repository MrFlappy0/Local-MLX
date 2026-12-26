import Foundation
import Observation

struct ComparisonSlotResult: Equatable {
    var text = ""
    var reasoning = ""
    var statusText = ""
    var isRunning = false
    var errorMessage: String?
    var metrics: GenerationMetrics?
    var peakMemoryBytes: Int?
}

@MainActor
@Observable
final class ModelComparisonViewModel {
    var modelAID: UUID?
    var modelBID: UUID?
    var prompt = ""
    /// The prompt the shown results answer, which the field may no longer hold.
    private(set) var answeredPrompt = ""
    /// Who gave the replies on screen, whatever is selected now.
    private(set) var answeredNameA: String?
    private(set) var answeredNameB: String?
    var isRunningComparison = false
    var resultA = ComparisonSlotResult()
    var resultB = ComparisonSlotResult()

    @ObservationIgnored
    private var comparisonTask: Task<Void, Never>?
    @ObservationIgnored
    private let makeEngine: () -> any ChatEngine

    init(makeEngine: @escaping () -> any ChatEngine = { LocalChatEngine() }) {
        self.makeEngine = makeEngine
    }

    func cancel() {
        comparisonTask?.cancel()
    }

    func startComparison(
        modelA: LocalModel,
        modelB: LocalModel,
        prompt: String,
        library: LocalModelLibrary,
        chatViewModel: LocalChatViewModel,
        settings: GenerationSettings,
        queuedStatus: String,
        loadingStatus: String,
        generatingStatus: String,
        cancelledStatus: String
    ) {
        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrompt.isEmpty, !isRunningComparison else { return }

        resultA = ComparisonSlotResult(statusText: queuedStatus)
        resultB = ComparisonSlotResult(statusText: queuedStatus)
        answeredPrompt = trimmedPrompt
        answeredNameA = modelA.name
        answeredNameB = modelB.name
        isRunningComparison = true

        comparisonTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                self.isRunningComparison = false
                self.comparisonTask = nil
            }

            guard await chatViewModel.beginComparison() else {
                let busyMessage = localizedString("Wait for the active chat or API request to finish before comparing models.")
                self.resultA = ComparisonSlotResult(errorMessage: busyMessage)
                self.resultB = ComparisonSlotResult(statusText: cancelledStatus)
                return
            }

            let engine = self.makeEngine()

            await self.runSingleModel(
                modelA,
                prompt: trimmedPrompt,
                library: library,
                settings: settings,
                engine: engine,
                loadingStatus: loadingStatus,
                generatingStatus: generatingStatus,
                cancelledStatus: cancelledStatus,
                update: { [weak self] in self?.resultA = $0 }
            )
            if !Task.isCancelled {
                await self.runSingleModel(
                    modelB,
                    prompt: trimmedPrompt,
                    library: library,
                    settings: settings,
                    engine: engine,
                    loadingStatus: loadingStatus,
                    generatingStatus: generatingStatus,
                    cancelledStatus: cancelledStatus,
                    update: { [weak self] in self?.resultB = $0 }
                )
            }
            await chatViewModel.endComparison()
        }
    }

    private func runSingleModel(
        _ model: LocalModel,
        prompt: String,
        library: LocalModelLibrary,
        settings: GenerationSettings,
        engine: any ChatEngine,
        loadingStatus: String,
        generatingStatus: String,
        cancelledStatus: String,
        update: @escaping @MainActor (ComparisonSlotResult) -> Void
    ) async {
        var slot = ComparisonSlotResult(statusText: loadingStatus, isRunning: true)
        update(slot)

        do {
            let directoryURL = try await library.directoryURL(for: model)
            if let refusal = ModelLoadingGuardrail.refusal(forModelAt: directoryURL) {
                slot.isRunning = false
                slot.errorMessage = refusal
                update(slot)
                return
            }
            try await engine.load(
                from: directoryURL,
                kind: model.kind,
                performanceProfile: settings.performanceProfile,
                initialSettings: settings
            )
            try Task.checkCancellation()
            slot.statusText = generatingStatus
            update(slot)

            let stream = try await engine.streamResponse(to: prompt, settings: settings)
            try await ChatStreamCoalescer.consume(stream: stream) { batch in
                if !batch.textDelta.isEmpty {
                    slot.text.append(batch.textDelta)
                }
                if !batch.reasoningDelta.isEmpty {
                    slot.reasoning.append(batch.reasoningDelta)
                }
                if let metrics = batch.metrics {
                    slot.metrics = metrics
                }
                update(slot)
            }
            slot.peakMemoryBytes = await engine.memorySnapshot().peakBytes
            slot.isRunning = false
            slot.statusText = ""
            update(slot)
        } catch is CancellationError {
            slot.isRunning = false
            slot.statusText = cancelledStatus
            update(slot)
        } catch {
            slot.isRunning = false
            slot.errorMessage = error.localizedDescription
            update(slot)
        }

        await engine.stopGeneration()
        _ = await engine.unload()
    }
}
