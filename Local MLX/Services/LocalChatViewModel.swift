import Foundation
import Observation

nonisolated struct PendingMCPToolApproval: Identifiable, Equatable, Sendable {
    let id = UUID()
    let assistantMessageID: UUID
    let originalUserPrompt: String
    let request: LocalMCPToolCallRequest
    let server: LocalMCPServerConfiguration
    let descriptor: LocalMCPToolDescriptor
}

enum LocalMLXPreferenceKeys {
    static let autoUnloadIntervalSeconds = "localMLX.autoUnloadIntervalSeconds"
}

@MainActor
@Observable
final class LocalChatViewModel {
    private struct ModelLoadRequest: Sendable {
        let modelID: UUID
        let name: String
        let directoryURL: URL
        let kind: LocalModelKind
        let performanceProfile: MLXPerformanceProfile
        let draftModelURL: URL?
        let draftModelEstimatedBytes: Int
        let initialSettings: GenerationSettings?
    }

    private(set) var messages: [ChatMessage] = []
    private(set) var isLoadingModel = false
    private(set) var isGenerating = false
    private(set) var isThinking = false
    private(set) var isBenchmarking = false
    private(set) var isUnloadingModel = false
    private(set) var activeExternalRequestCount = 0
    private(set) var errorMessage: String?
    private(set) var loadedModelID: UUID?
    private(set) var loadedModelName: String?
    private(set) var loadedModelKind: LocalModelKind = .text
    private(set) var isResettingConversation = false
    private(set) var pendingConversationRestoreID: UUID?
    private(set) var currentConversationTitle = LocalConversation.untitledTitle
    private(set) var currentSystemInstruction = ""
    private(set) var contextTokenCount: Int?

    // Live MLX performance telemetry
    private(set) var liveTokensPerSecond: Double?
    private(set) var liveThroughputSamples: [ThroughputSample] = []
    private(set) var liveGeneratedCharacters = 0
    private(set) var prefillProgress: Double?
    private(set) var loadedModelMemoryBytes: Int?
    private(set) var lastModelLoadDuration: TimeInterval?
    private(set) var gpuMemorySnapshot: MLXMemorySnapshot?
    private(set) var lastBenchmarkResult: ModelBenchmarkResult?
    private(set) var recentConversations: [LocalConversation] = []
    private(set) var activeConversationID: UUID
    private(set) var activeToolWorkspaceID: UUID?
    private(set) var activeToolWorkspaceName: String?
    var isMCPToolsEnabled = false
    private(set) var availableMCPServers: [LocalMCPServerConfiguration] = []
    private(set) var availableMCPTools: [LocalMCPToolDescriptor] = []
    private(set) var pendingMCPApproval: PendingMCPToolApproval?

    var currentAutoUnloadIntervalSeconds: Int {
        storedAutoUnloadIntervalSeconds()
    }

    var isBusy: Bool {
        isLoadingModel
            || isGenerating
            || isBenchmarking
            || isServingExternalRequest
            || isUnloadingModel
            || isResettingConversation
    }

    var onConversationSaved: (@Sendable (LocalConversation) async -> Void)?

    private let engine: LocalChatEngine
    private let conversationStore: LocalConversationStore
    @ObservationIgnored
    private var pendingModelLoad: ModelLoadRequest?
    @ObservationIgnored
    private var activeModelRequest: ModelLoadRequest?
    @ObservationIgnored
    private var unloadedModelRequest: ModelLoadRequest?
    private var autoUnloadIntervalSeconds = 1_800
    @ObservationIgnored
    private var autoUnloadTask: Task<Void, Never>?
    @ObservationIgnored
    private var lastModelActivity = Date.now
    private var conversationID = UUID()
    private var conversationCreatedAt = Date.now
    private var generationSaveTask: Task<Void, Never>?
    private var stopRequested = false
    private var generationCompletionWaiters: [CheckedContinuation<Void, Never>] = []

    // Streaming coalescing state (~35ms batching to minimize SwiftUI diff overhead)
    @ObservationIgnored
    private var pendingTextBuffer = ""
    @ObservationIgnored
    private var pendingReasoningBuffer = ""
    @ObservationIgnored
    private var pendingCharCount = 0
    @ObservationIgnored
    private var pendingIsThinking = false
    @ObservationIgnored
    private var streamFlushTask: Task<Void, Never>?
    @ObservationIgnored
    private var streamFirstChunkAt: Date?
    @ObservationIgnored
    private var approximateTokenEvents = 0

    @ObservationIgnored
    private let widgetPublisher = WidgetSnapshotPublisher()

    #if os(iOS) && canImport(ActivityKit)
    @ObservationIgnored
    private let liveActivityManager = LocalMLXLiveActivityManager()
    #endif

    var isServingExternalRequest: Bool {
        activeExternalRequestCount > 0
    }

    init(
        engine: LocalChatEngine = LocalChatEngine(),
        conversationStore: LocalConversationStore = LocalConversationStore()
    ) {
        let initialID = UUID()
        self.engine = engine
        self.conversationStore = conversationStore
        self.conversationID = initialID
        self.activeConversationID = initialID
        PlatformRuntimeMonitor.shared.onMemoryWarning = { [weak self] in
            Task { @MainActor [weak self] in
                await self?.handleMemoryWarning()
            }
        }
    }

    func handleBackgroundTransition() async {
        await engine.trimCacheForBackground()
        await refreshMemorySnapshot()
    }

    func handleMemoryWarning() async {
        let shouldUnloadIfIdle = AppleSiliconHardwareProfile.current.isMobileDevice
        let didUnload = await engine.handleMemoryPressure(unloadIfIdle: shouldUnloadIfIdle)
        if didUnload {
            if let activeModelRequest {
                unloadedModelRequest = activeModelRequest
            }
            loadedModelID = nil
            loadedModelName = nil
            loadedModelMemoryBytes = nil
        }
        await refreshMemorySnapshot()
        publishWidgetSnapshot()
    }

    func refreshRecentConversations() async {
        do {
            let snapshot = try await conversationStore.load()
            recentConversations = snapshot.conversations
            publishWidgetSnapshot()
        } catch {
            // Keep existing list on transient read issues
        }
    }

    func refreshMemorySnapshot() async {
        let snapshot = await engine.memorySnapshot()
        gpuMemorySnapshot = snapshot
        if loadedModelMemoryBytes == nil {
            loadedModelMemoryBytes = snapshot.modelBytes
        }
    }

    func load(
        modelID: UUID,
        name: String,
        directoryURL: URL,
        kind: LocalModelKind = .text,
        performanceProfile: MLXPerformanceProfile = .platformDefault,
        draftModelURL: URL? = nil,
        draftModelEstimatedBytes: Int = 0,
        initialSettings: GenerationSettings? = nil
    ) async {
        if loadedModelID == modelID, loadedModelKind == kind {
            pendingModelLoad = nil
            recordModelActivity()
            await restorePendingConversationIfPossible()
            return
        }

        pendingModelLoad = ModelLoadRequest(
            modelID: modelID,
            name: name,
            directoryURL: directoryURL,
            kind: kind,
            performanceProfile: performanceProfile,
            draftModelURL: draftModelURL,
            draftModelEstimatedBytes: draftModelEstimatedBytes,
            initialSettings: initialSettings
        )
        await loadPendingModelIfPossible()
    }

    private func loadPendingModelIfPossible() async {
        guard !isLoadingModel,
              !isGenerating,
              !isBenchmarking,
              !isServingExternalRequest,
              !isUnloadingModel,
              !isResettingConversation,
              let request = pendingModelLoad
        else {
            return
        }
        pendingModelLoad = nil
        guard loadedModelID != request.modelID else { return }

        let isRestoringUnloadedModel = unloadedModelRequest?.modelID == request.modelID
            && unloadedModelRequest?.kind == request.kind
        let hasActiveTranscript = !messages.isEmpty && pendingConversationRestoreID == nil

        if !isRestoringUnloadedModel {
            guard await saveCurrentConversationIfNeeded() else {
                pendingModelLoad = request
                return
            }
            if !hasActiveTranscript {
                let nextID = UUID()
                conversationID = nextID
                activeConversationID = nextID
                conversationCreatedAt = .now
                currentConversationTitle = LocalConversation.untitledTitle
                currentSystemInstruction = ""
                contextTokenCount = nil
                messages = []
            }
        }

        autoUnloadTask?.cancel()
        autoUnloadTask = nil
        isLoadingModel = true
        errorMessage = nil
        loadedModelID = nil
        loadedModelName = nil
        loadedModelKind = .text
        loadedModelMemoryBytes = nil
        lastModelLoadDuration = nil
        lastBenchmarkResult = nil
        publishWidgetSnapshot(statusOverride: String(localized: "Loading Model"))


    #if os(iOS) && canImport(ActivityKit)
        liveActivityManager.start(
            modelName: request.name,
            conversationTitle: currentConversationTitle,
            phase: .loading
        )
        #endif

        do {
            try await engine.load(
                from: request.directoryURL,
                kind: request.kind,
                performanceProfile: request.performanceProfile,
                draftModelURL: request.draftModelURL,
                draftModelEstimatedBytes: request.draftModelEstimatedBytes,
                initialSettings: request.initialSettings
            )
            await engine.warmUpLoadedModel(
                performanceProfile: request.performanceProfile,
                settings: request.initialSettings
            )
            if isRestoringUnloadedModel || (hasActiveTranscript && !messages.isEmpty) {
                try await engine.restore(
                    history: messages,
                    instructions: currentSystemInstruction
                )
            }
            loadedModelID = request.modelID
            loadedModelName = request.name
            loadedModelKind = request.kind
            activeModelRequest = request
            unloadedModelRequest = nil
            lastModelLoadDuration = await engine.loadDuration()
            let snapshot = await engine.memorySnapshot()
            gpuMemorySnapshot = snapshot
            loadedModelMemoryBytes = snapshot.modelBytes
            recordModelActivity()
        } catch {
            if isRestoringUnloadedModel {
                _ = await engine.unload()
            }
            errorMessage = error.localizedDescription
        }

        isLoadingModel = false

    #if os(iOS) && canImport(ActivityKit)
        liveActivityManager.endImmediately()
        #endif
        publishWidgetSnapshot()
        await restorePendingConversationIfPossible()
        await loadPendingModelIfPossible()
    }

    func send(
        _ prompt: String,
        attachments: [DocumentAttachment] = [],
        settings: GenerationSettings = .default
    ) async {
        let prompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }
        guard !isLoadingModel, !isGenerating, !isBenchmarking, !isServingExternalRequest, !isUnloadingModel, !isResettingConversation else { return }
        guard loadedModelID != nil else {
            errorMessage = String(localized: "Load a local model before sending a message.")
            return
        }

        errorMessage = nil
        recordModelActivity()
        let promptResult = DocumentPromptBuilder.buildResult(prompt: prompt, attachments: attachments)

        let userMessage = ChatMessage(
            id: UUID(),
            role: .user,
            content: prompt,
            modelPrompt: promptResult.prompt == prompt ? nil : promptResult.prompt,
            attachments: attachments.isEmpty ? nil : attachments,
            sourceSegments: promptResult.sourceSegments.isEmpty ? nil : promptResult.sourceSegments
        )
        messages.append(userMessage)
        #if os(iOS)
        IOSHaptics.impactLight()
        #endif
        await generateResponse(for: userMessage, settings: settings)
    }

    /// Replaces any user turn and branches the conversation by regenerating from that point.
    func editPrompt(
        messageID: UUID,
        newContent: String,
        attachments: [DocumentAttachment] = [],
        settings: GenerationSettings = .default
    ) async {
        let trimmed = newContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !isLoadingModel,
              !isGenerating,
              !isBenchmarking,
              !isServingExternalRequest,
              !isUnloadingModel,
              !isResettingConversation,
              loadedModelID != nil,
              let userIndex = messages.firstIndex(where: { $0.id == messageID && $0.role == .user })
        else { return }

        let previousMessages = messages
        let previousUserMessage = messages[userIndex]
        let promptResult = DocumentPromptBuilder.buildResult(prompt: trimmed, attachments: attachments)
        let editedUserMessage = ChatMessage(
            id: previousUserMessage.id,
            role: .user,
            content: trimmed,
            modelPrompt: promptResult.prompt == trimmed ? nil : promptResult.prompt,
            attachments: attachments.isEmpty ? nil : attachments,
            sourceSegments: promptResult.sourceSegments.isEmpty ? nil : promptResult.sourceSegments
        )
        let historyBeforeUser = Array(messages.prefix(userIndex))
        messages = historyBeforeUser + [editedUserMessage]
        contextTokenCount = nil
        errorMessage = nil
        isResettingConversation = true

        do {
            // Seed ChatSession strictly with turns before `userIndex` so the edited user prompt is not duplicated.
            try await engine.restore(history: historyBeforeUser, instructions: currentSystemInstruction)
            isResettingConversation = false
            await generateResponse(for: editedUserMessage, settings: settings)
        } catch {
            messages = previousMessages
            errorMessage = error.localizedDescription
            try? await engine.restore(history: previousMessages, instructions: currentSystemInstruction)
            isResettingConversation = false
        }
    }

    /// Replaces the most recent user turn and generates a new answer from that point.
    func editLatestPrompt(
        _ prompt: String,
        attachments: [DocumentAttachment] = [],
        settings: GenerationSettings = .default
    ) async {
        guard messages.count >= 2,
              messages[messages.count - 1].role == .assistant,
              messages[messages.count - 2].role == .user
        else { return }
        await editPrompt(
            messageID: messages[messages.count - 2].id,
            newContent: prompt,
            attachments: attachments,
            settings: settings
        )
    }

    /// Branches from any assistant turn, removing subsequent turns and regenerating that reply.
    func regenerateResponse(
        forAssistantMessageID messageID: UUID,
        settings: GenerationSettings = .default
    ) async {
        guard !isLoadingModel,
              !isGenerating,
              !isBenchmarking,
              !isServingExternalRequest,
              !isUnloadingModel,
              !isResettingConversation,
              loadedModelID != nil,
              let assistantIndex = messages.firstIndex(where: { $0.id == messageID && $0.role == .assistant }),
              assistantIndex > 0,
              messages[assistantIndex - 1].role == .user
        else { return }

        let userIndex = assistantIndex - 1
        let targetUserMessage = messages[userIndex]
        let previousAssistant = messages[assistantIndex]
        let previousMessages = messages
        let historyBeforeUser = Array(messages.prefix(userIndex))

        let preservedVersions: [ChatMessageVersion]
        if let existing = previousAssistant.versions, !existing.isEmpty {
            preservedVersions = existing
        } else {
            preservedVersions = [
                ChatMessageVersion(
                    content: previousAssistant.content,
                    reasoningContent: previousAssistant.reasoningContent,
                    generationMetrics: previousAssistant.generationMetrics
                )
            ]
        }

        messages = Array(messages.prefix(assistantIndex))
        contextTokenCount = nil
        errorMessage = nil
        isResettingConversation = true

        do {
            // Seed ChatSession strictly before `userIndex` so `targetUserMessage` is sent once.
            try await engine.restore(history: historyBeforeUser, instructions: currentSystemInstruction)
            isResettingConversation = false
            await generateResponse(
                for: targetUserMessage,
                settings: settings,
                existingVersions: preservedVersions
            )
        } catch {
            messages = previousMessages
            errorMessage = error.localizedDescription
            try? await engine.restore(history: previousMessages, instructions: currentSystemInstruction)
            isResettingConversation = false
        }
    }

    /// Switches an assistant turn between previously generated branch versions (1/2, 2/2, etc.).
    func selectMessageVersion(messageID: UUID, index: Int) async {
        guard !isBusy,
              let messageIndex = messages.firstIndex(where: { $0.id == messageID && $0.role == .assistant }),
              let versions = messages[messageIndex].versions,
              versions.indices.contains(index)
        else { return }

        let version = versions[index]
        messages[messageIndex].content = version.content
        messages[messageIndex].reasoningContent = version.reasoningContent
        messages[messageIndex].generationMetrics = version.generationMetrics
        messages[messageIndex].activeVersionIndex = index

        if loadedModelID != nil {
            try? await engine.restore(history: messages, instructions: currentSystemInstruction)
        }
        _ = await saveCurrentConversationIfNeeded()
    }

    func setActiveToolWorkspace(id: UUID?, name: String?) {
        activeToolWorkspaceID = id
        activeToolWorkspaceName = name
    }

    func refreshMCPTools() async {
        let servers = ((try? await LocalMCPClientService.shared.servers()) ?? []).filter(\.isEnabled)
        availableMCPServers = servers
        var collected: [LocalMCPToolDescriptor] = []
        for server in servers {
            if let tools = try? await LocalMCPClientService.shared.discoverTools(for: server) {
                collected.append(contentsOf: tools)
            }
        }
        availableMCPTools = collected
    }

    func rejectPendingMCPToolCall() {
        if let approval = pendingMCPApproval,
           let idx = messages.firstIndex(where: { $0.id == approval.assistantMessageID }) {
            let cleaned = messages[idx].content
                .replacingOccurrences(of: #"<tool_call>[\s\S]*?</tool_call>"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            messages[idx].content = cleaned.isEmpty
                ? String(localized: "Tool execution was declined.")
                : cleaned
        }
        pendingMCPApproval = nil
    }

    func approvePendingMCPToolCall(settings: GenerationSettings = .default) async {
        guard let approval = pendingMCPApproval,
              !isGenerating, !isLoadingModel, !isBenchmarking, !isServingExternalRequest, !isUnloadingModel, !isResettingConversation
        else { return }
        pendingMCPApproval = nil

        isGenerating = true
        isThinking = false
        pendingIsThinking = false
        prefillProgress = nil
        pendingTextBuffer = ""
        pendingReasoningBuffer = ""

        defer {
            finishGeneration()
            publishWidgetSnapshot()
        }

        let toolResultText: String
        do {
            toolResultText = try await LocalMCPClientService.shared.callTool(
                name: approval.request.toolName,
                arguments: approval.request.decodedArguments(),
                on: approval.server,
                userApproved: true
            )
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        let assistantMessageID = approval.assistantMessageID
        if let idx = messages.firstIndex(where: { $0.id == assistantMessageID }) {
            messages[idx].content = "<tool_result>\n\(toolResultText)\n</tool_result>\n\n"
            messages[idx].reasoningContent = nil
            messages[idx].generationMetrics = nil
        }

        do {
            let followUpPrompt = LocalToolCallParser.mcpToolResultPrompt(
                originalUserPrompt: approval.originalUserPrompt,
                toolName: approval.request.toolName,
                resultText: toolResultText
            )
            let stream = try await engine.streamResponse(to: followUpPrompt, settings: settings)
            try await consumeEngineStream(stream, for: assistantMessageID, expectedConversationID: nil)
            _ = await saveCurrentConversationIfNeeded()
        } catch is CancellationError {
            flushStreamBuffers(for: assistantMessageID)
        } catch {
            flushStreamBuffers(for: assistantMessageID)
            errorMessage = error.localizedDescription
        }
    }

    func setAutoUnloadInterval(_ seconds: Int) {
        let sanitized = max(seconds, 0)
        UserDefaults.standard.set(sanitized, forKey: LocalMLXPreferenceKeys.autoUnloadIntervalSeconds)
        autoUnloadIntervalSeconds = sanitized
        recordModelActivity()
    }

    /// Rebuilds the session without the most recent assistant message and streams it again.
    func regenerateLatestResponse(settings: GenerationSettings = .default) async {
        guard let lastAssistant = messages.last(where: { $0.role == .assistant }),
              messages.last?.id == lastAssistant.id
        else { return }
        await regenerateResponse(forAssistantMessageID: lastAssistant.id, settings: settings)
    }

    /// Returns an in-memory snapshot of the current conversation without forcing a disk read.
    func currentConversationSnapshot() -> LocalConversation? {
        guard !messages.isEmpty else { return nil }
        let title = currentConversationTitle == LocalConversation.untitledTitle
            ? LocalConversation.suggestedTitle(from: messages)
            : currentConversationTitle
        return LocalConversation(
            id: conversationID,
            title: title,
            createdAt: conversationCreatedAt,
            updatedAt: .now,
            modelID: loadedModelID,
            modelName: loadedModelName,
            systemInstruction: currentSystemInstruction.isEmpty ? nil : currentSystemInstruction,
            messages: messages
        )
    }

    /// Runs a deterministic local benchmark on the loaded model without altering the active conversation.
    @discardableResult
    func runModelBenchmark(settings: GenerationSettings = .default) async -> ModelBenchmarkResult? {
        guard !isLoadingModel,
              !isGenerating,
              !isBenchmarking,
              !isServingExternalRequest,
              !isUnloadingModel,
              !isResettingConversation
        else { return nil }

        guard let modelName = loadedModelName else {
            errorMessage = String(localized: "Load a local model before running a benchmark.")
            return nil
        }

        isBenchmarking = true
        errorMessage = nil
        autoUnloadTask?.cancel()
        autoUnloadTask = nil
        defer {
            isBenchmarking = false
            recordModelActivity()
        }

        do {
            let result = try await engine.runBenchmark(modelName: modelName, settings: settings)
            lastBenchmarkResult = result
            Task {
                _ = try? await BenchmarkHistoryStore.shared.append(BenchmarkHistoryEntry(result: result))
            }
            await refreshMemorySnapshot()
            return result
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// Updates instructions for this conversation and the active MLX session.
    func updateSystemInstruction(_ instruction: String) async {
        guard !isGenerating, !isBenchmarking, !isLoadingModel, !isServingExternalRequest, !isUnloadingModel, !isResettingConversation else { return }
        let trimmed = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= 8_000 else {
            errorMessage = String(localized: "Conversation instructions must be 8,000 characters or fewer.")
            return
        }

        if loadedModelID != nil {
            do {
                try await engine.setInstructions(trimmed.isEmpty ? nil : trimmed)
            } catch {
                errorMessage = error.localizedDescription
                return
            }
            contextTokenCount = nil
        }
        currentSystemInstruction = trimmed
        _ = await saveCurrentConversationIfNeeded()
    }

    /// Deletes a conversation from local history and resets the active chat if it was open.
    func deleteConversation(_ conversation: LocalConversation) async {
        do {
            let updatedSnapshot = try await conversationStore.delete(id: conversation.id)
            recentConversations = updatedSnapshot.conversations
            try? await iCloudConversationSyncService().deleteRemoteConversation(id: conversation.id)
            if conversation.id == conversationID {
                await newConversation()
            } else {
                publishWidgetSnapshot()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Renames a conversation in local history and updates the active title if needed.
    func renameConversation(_ conversation: LocalConversation, to newTitle: String) async {
        do {
            let updated = try await conversationStore.rename(id: conversation.id, to: newTitle)
            if updated.id == conversationID {
                currentConversationTitle = updated.title
            }
            upsertRecentConversation(updated)
            publishWidgetSnapshot()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func togglePin(for conversation: LocalConversation) async {
        do {
            let updated = try await conversationStore.setPinned(!conversation.pinned, id: conversation.id)
            upsertRecentConversation(updated)
            publishWidgetSnapshot()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setProjectName(_ projectName: String?, for conversation: LocalConversation) async {
        do {
            let updated = try await conversationStore.setProjectName(projectName, id: conversation.id)
            upsertRecentConversation(updated)
            publishWidgetSnapshot()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Serves an external local API request without changing the visible conversation or its history.
    func streamExternalCompletion(
        messages: [LocalAPIMessage],
        settings: GenerationSettings
    ) async throws -> AsyncThrowingStream<String, Error> {
        if loadedModelID == nil, let request = unloadedModelRequest {
            await load(
                modelID: request.modelID,
                name: request.name,
                directoryURL: request.directoryURL,
                kind: request.kind,
                performanceProfile: settings.performanceProfile,
                draftModelURL: request.draftModelURL,
                draftModelEstimatedBytes: request.draftModelEstimatedBytes
            )
        }
        guard loadedModelID != nil else {
            throw LocalChatViewModelError.modelNotLoaded
        }
        activeExternalRequestCount += 1
        recordModelActivity()
        publishWidgetSnapshot()
        do {
            let modelStream = try await engine.streamExternalCompletion(messages: messages, settings: settings)
            let (stream, continuation) = AsyncThrowingStream<String, Error>.makeStream()
            let forwardingTask = Task.detached(priority: .userInitiated) { [weak self] in
                defer {
                    Task { @MainActor [weak self] in
                        self?.finishExternalRequest()
                    }
                }
                do {
                    for try await chunk in modelStream {
                        try Task.checkCancellation()
                        continuation.yield(chunk)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { @Sendable termination in
                if case .cancelled = termination {
                    forwardingTask.cancel()
                }
            }
            return stream
        } catch {
            finishExternalRequest()
            throw error
        }
    }

    private func finishExternalRequest() {
        guard activeExternalRequestCount > 0 else { return }
        activeExternalRequestCount -= 1
        guard activeExternalRequestCount == 0 else { return }
        recordModelActivity()
        publishWidgetSnapshot()
        Task {
            await refreshMemorySnapshot()
            await loadPendingModelIfPossible()
        }
    }

    /// Restarts the idle countdown after meaningful use of the loaded model.
    func recordModelActivity() {
        lastModelActivity = .now
        autoUnloadIntervalSeconds = storedAutoUnloadIntervalSeconds()
        autoUnloadTask?.cancel()
        autoUnloadTask = nil
        guard autoUnloadIntervalSeconds > 0,
              loadedModelID != nil,
              !isLoadingModel,
              !isGenerating,
              !isBenchmarking,
              !isServingExternalRequest,
              !isUnloadingModel
        else { return }

        let modelID = loadedModelID
        autoUnloadTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled, self.loadedModelID == modelID {
                self.autoUnloadIntervalSeconds = self.storedAutoUnloadIntervalSeconds()
                guard self.autoUnloadIntervalSeconds > 0 else { return }
                guard !self.isServingExternalRequest,
                      !self.isGenerating,
                      !self.isBenchmarking,
                      !self.isLoadingModel,
                      !self.isResettingConversation,
                      !self.isUnloadingModel
                else { return }

                let idleDuration = Date.now.timeIntervalSince(self.lastModelActivity)
                let remaining = Double(self.autoUnloadIntervalSeconds) - idleDuration
                if remaining <= 0 {
                    _ = await self.unloadModel()
                    return
                }

                do {
                    try await Task.sleep(for: .seconds(min(remaining, 60)))
                } catch {
                    return
                }
            }
        }
    }

    private func storedAutoUnloadIntervalSeconds() -> Int {
        guard UserDefaults.standard.object(forKey: LocalMLXPreferenceKeys.autoUnloadIntervalSeconds) != nil else {
            return 1_800
        }
        return max(UserDefaults.standard.integer(forKey: LocalMLXPreferenceKeys.autoUnloadIntervalSeconds), 0)
    }

    /// Releases the active MLX session while preserving the installed model,
    /// selected model identity, transcript, and conversation instructions.
    @discardableResult
    func unloadModel() async -> Bool {
        guard !isLoadingModel,
              !isGenerating,
              !isBenchmarking,
              !isServingExternalRequest,
              !isUnloadingModel,
              !isResettingConversation
        else { return false }
        guard loadedModelID != nil else { return true }

        isUnloadingModel = true
        autoUnloadTask?.cancel()
        autoUnloadTask = nil
        defer { isUnloadingModel = false }

        await finishPendingGenerationSave()
        guard await saveCurrentConversationIfNeeded() else { return false }
        guard await engine.unload() else { return false }

        unloadedModelRequest = activeModelRequest
        loadedModelID = nil
        loadedModelName = nil
        loadedModelKind = .text
        contextTokenCount = nil
        loadedModelMemoryBytes = nil
        lastModelLoadDuration = nil
        gpuMemorySnapshot = await engine.memorySnapshot()
        publishWidgetSnapshot()
        return true
    }

    private func generateResponse(
        for userMessage: ChatMessage,
        settings: GenerationSettings,
        existingVersions: [ChatMessageVersion]? = nil
    ) async {
        guard !isGenerating, !isBenchmarking, !isLoadingModel, !isServingExternalRequest, !isUnloadingModel, !isResettingConversation else { return }
        isGenerating = true
        isThinking = false
        pendingIsThinking = false
        prefillProgress = nil
        liveTokensPerSecond = nil
        liveThroughputSamples = []
        liveGeneratedCharacters = 0
        pendingCharCount = 0
        streamFirstChunkAt = nil
        approximateTokenEvents = 0
        pendingTextBuffer = ""
        pendingReasoningBuffer = ""
        autoUnloadTask?.cancel()
        autoUnloadTask = nil
        contextTokenCount = nil

        let activeConversationID = conversationID
        let assistantMessageID = UUID()
        messages.append(
            ChatMessage(
                id: assistantMessageID,
                role: .assistant,
                content: "",
                modelName: loadedModelName
            )
        )

        // Persist the user's prompt before potentially lengthy model generation.
        _ = await saveCurrentConversationIfNeeded()


    #if os(iOS) && canImport(ActivityKit)
        liveActivityManager.start(
            modelName: loadedModelName ?? "Local MLX",
            conversationTitle: currentConversationTitle,
            phase: .generating
        )
        #endif
        publishWidgetSnapshot()

        do {
            var effectiveInstruction = currentSystemInstruction
            if let workspaceName = activeToolWorkspaceName, activeToolWorkspaceID != nil {
                let addendum = LocalToolCallParser.toolSystemPrompt(workspaceName: workspaceName)
                effectiveInstruction = effectiveInstruction.isEmpty
                    ? addendum
                    : "\(effectiveInstruction)\n\n\(addendum)"
            }
            if isMCPToolsEnabled && !availableMCPTools.isEmpty {
                let mcpAddendum = LocalToolCallParser.mcpToolSystemPrompt(tools: availableMCPTools)
                effectiveInstruction = effectiveInstruction.isEmpty
                    ? mcpAddendum
                    : "\(effectiveInstruction)\n\n\(mcpAddendum)"
            }
            if settings.jsonModeEnabled {
                let jsonAddendum: String
                if !settings.jsonSchema.isEmpty {
                    jsonAddendum = "Respond ONLY with valid JSON matching this JSON Schema (no markdown fences, no commentary):\n\(settings.jsonSchema)"
                } else {
                    jsonAddendum = "Respond ONLY with a single valid JSON object (no markdown fences, no commentary)."
                }
                effectiveInstruction = effectiveInstruction.isEmpty
                    ? jsonAddendum
                    : "\(effectiveInstruction)\n\n\(jsonAddendum)"
            }
            try await engine.setInstructions(effectiveInstruction.isEmpty ? nil : effectiveInstruction)
            let stream = try await engine.streamResponse(
                to: userMessage.modelPrompt ?? userMessage.content,
                settings: settings,
                images: loadedModelKind == .vision
                    ? (userMessage.attachments ?? []).compactMap(\.imageData)
                    : []
            )
            if stopRequested || activeConversationID != conversationID {
                await engine.stopGeneration()
            } else {
                try await consumeEngineStream(stream, for: assistantMessageID, expectedConversationID: conversationID)
            }
            try Task.checkCancellation()

            // Optional 1-round-trip structured local workspace search tool call.
            if let workspaceID = activeToolWorkspaceID,
               let workspaceName = activeToolWorkspaceName,
               !stopRequested,
               activeConversationID == conversationID,
               let firstPassMessage = message(withID: assistantMessageID),
               let toolRequest = LocalToolCallParser.parse(firstPassMessage.content)
            {
                let retrieved = (try? await LocalDocumentWorkspaceStore.shared.retrievedAttachments(
                    in: workspaceID,
                    query: toolRequest.query,
                    maximumResults: 4
                )) ?? []
                if !retrieved.isEmpty {
                    let built = DocumentPromptBuilder.buildResult(prompt: userMessage.content, attachments: retrieved)
                    if let userIdx = messages.firstIndex(where: { $0.id == userMessage.id }) {
                        let existingSegments = messages[userIdx].sourceSegments ?? []
                        messages[userIdx].sourceSegments = existingSegments + built.sourceSegments
                    }
                }

                if let idx = messages.firstIndex(where: { $0.id == assistantMessageID }) {
                    messages[idx].content = ""
                    messages[idx].reasoningContent = nil
                    messages[idx].generationMetrics = nil
                }
                pendingTextBuffer = ""
                pendingReasoningBuffer = ""

                let followUpPrompt = LocalToolCallParser.toolResultPrompt(
                    originalUserPrompt: userMessage.content,
                    workspaceName: workspaceName,
                    query: toolRequest.query,
                    attachments: retrieved
                )
                let toolStream = try await engine.streamResponse(to: followUpPrompt, settings: settings)
                try await consumeEngineStream(toolStream, for: assistantMessageID, expectedConversationID: conversationID)
                try Task.checkCancellation()
            } else if isMCPToolsEnabled,
                      !availableMCPTools.isEmpty,
                      !stopRequested,
                      activeConversationID == conversationID,
                      let firstPassMessage = message(withID: assistantMessageID),
                      let mcpRequest = LocalToolCallParser.parseMCPCall(firstPassMessage.content, availableTools: availableMCPTools),
                      let descriptor = availableMCPTools.first(where: { $0.name == mcpRequest.toolName }),
                      let server = availableMCPServers.first(where: { $0.id == descriptor.serverID })
            {
                let approval = PendingMCPToolApproval(
                    assistantMessageID: assistantMessageID,
                    originalUserPrompt: userMessage.content,
                    request: mcpRequest,
                    server: server,
                    descriptor: descriptor
                )
                if !descriptor.requiresExplicitConfirmation {
                    pendingMCPApproval = approval
                    finishGeneration()
                    await approvePendingMCPToolCall(settings: settings)
                } else {
                    pendingMCPApproval = approval
                }
            }

            if activeConversationID == conversationID,
               let assistantMessage = message(withID: assistantMessageID),
               assistantMessage.content.isEmpty,
               (assistantMessage.reasoningContent ?? "").isEmpty {
                removeMessage(withID: assistantMessageID)
                errorMessage = String(localized: "The model returned no response text.")
            } else if activeConversationID == conversationID,
                      var versions = existingVersions,
                      let assistantIdx = messages.firstIndex(where: { $0.id == assistantMessageID })
            {
                let latest = messages[assistantIdx]
                versions.append(ChatMessageVersion(
                    content: latest.content,
                    reasoningContent: latest.reasoningContent,
                    generationMetrics: latest.generationMetrics
                ))
                messages[assistantIdx].versions = versions
                messages[assistantIdx].activeVersionIndex = versions.count - 1
            }
        } catch is CancellationError {
            flushStreamBuffers(for: assistantMessageID)
            if activeConversationID == conversationID {
                removeEmptyAssistantMessage(withID: assistantMessageID)
                if !stopRequested {
                    errorMessage = String(
                        localized: "Generation was cancelled; any partial response may be incomplete."
                    )
                }
            }
        } catch {
            flushStreamBuffers(for: assistantMessageID)
            if activeConversationID == conversationID {
                removeEmptyAssistantMessage(withID: assistantMessageID)
                errorMessage = error.localizedDescription
            }
        }

        streamFlushTask?.cancel()
        streamFlushTask = nil
        isThinking = false
        pendingIsThinking = false
        prefillProgress = nil

        await finishPendingGenerationSave()
        let finalMessage = message(withID: assistantMessageID)
        let finalChars = finalMessage?.content.count ?? liveGeneratedCharacters
        let finalTPS = finalMessage?.generationMetrics?.tokensPerSecond ?? liveTokensPerSecond

        finishGeneration()
        _ = await saveCurrentConversationIfNeeded()
        await refreshMemorySnapshot()

        #if os(iOS) && canImport(ActivityKit)
        liveActivityManager.finish(
            generatedCharacters: finalChars,
            tokensPerSecond: finalTPS,
            conversationTitle: currentConversationTitle
        )
        #endif
        publishWidgetSnapshot()

        await restorePendingConversationIfPossible()
        await loadPendingModelIfPossible()
        recordModelActivity()
    }

    /// Cancels generation while preserving the conversation and any partial text.
    func stopGeneration() async {
        guard isGenerating else { return }
        stopRequested = true
        await engine.stopGeneration()
        await waitForGenerationToFinish()
    }

    /// Starts a fresh MLX chat session and clears the previous conversation.
    func newConversation() async {
        guard !isLoadingModel, !isBenchmarking, !isServingExternalRequest, !isUnloadingModel, !isResettingConversation else { return }

        isResettingConversation = true
        if isGenerating {
            stopRequested = true
            await engine.stopGeneration()
            await waitForGenerationToFinish()
        }
        guard await saveCurrentConversationIfNeeded() else {
            isResettingConversation = false
            return
        }
        pendingConversationRestoreID = nil
        errorMessage = nil

        var resetSucceeded = true
        do {
            try await engine.reset()
        } catch {
            await waitForGenerationToFinish()
            errorMessage = error.localizedDescription
            resetSucceeded = false
        }

        if resetSucceeded {
            messages = []
            let nextID = UUID()
            conversationID = nextID
            activeConversationID = nextID
            conversationCreatedAt = .now
            currentConversationTitle = LocalConversation.untitledTitle
            currentSystemInstruction = ""
            contextTokenCount = nil
            liveTokensPerSecond = nil
            liveGeneratedCharacters = 0
            prefillProgress = nil
        }
        isResettingConversation = false
        publishWidgetSnapshot()
        await loadPendingModelIfPossible()
    }

    /// Queues a saved transcript; ChatView restores it as soon as its model is loaded.
    func queueRestore(_ conversation: LocalConversation) {
        pendingConversationRestoreID = conversation.id
        Task { await restorePendingConversationIfPossible() }
    }

    func restorePendingConversationIfPossible() async {
        guard let requestedConversationID = pendingConversationRestoreID,
              !isLoadingModel,
              !isGenerating,
              !isBenchmarking,
              !isServingExternalRequest,
              !isUnloadingModel,
              !isResettingConversation
        else {
            return
        }

        isResettingConversation = true
        guard await saveCurrentConversationIfNeeded() else {
            isResettingConversation = false
            return
        }

        let previousMessages = messages
        let previousSystemInstruction = currentSystemInstruction
        do {
            guard let conversation = try await conversationStore.readConversation(id: requestedConversationID) else {
                pendingConversationRestoreID = nil
                errorMessage = String(localized: "This conversation is no longer available in local history.")
                isResettingConversation = false
                return
            }
            guard conversation.modelID == loadedModelID else {
                errorMessage = String(localized: "Load the conversation's local model before restoring this history.")
                isResettingConversation = false
                return
            }

            try await engine.reset()
            try await engine.restore(
                history: conversation.messages,
                instructions: conversation.systemInstruction
            )
            conversationID = conversation.id
            activeConversationID = conversation.id
            conversationCreatedAt = conversation.createdAt
            currentConversationTitle = conversation.title
            messages = conversation.messages
            currentSystemInstruction = conversation.systemInstruction ?? ""
            contextTokenCount = await engine.contextTokenCount()
            liveTokensPerSecond = conversation.messages.last(where: { $0.role == .assistant })?.generationMetrics?.tokensPerSecond
            pendingConversationRestoreID = nil
            errorMessage = nil
        } catch {
            do {
                try await engine.reset()
                try await engine.restore(history: previousMessages, instructions: previousSystemInstruction)
            } catch {
                // Keep original error
            }
            currentSystemInstruction = previousSystemInstruction
            errorMessage = error.localizedDescription
        }
        isResettingConversation = false
        publishWidgetSnapshot()
    }

    func reportError(_ message: String) {
        errorMessage = message
    }

    func clearError() {
        errorMessage = nil
    }

    private func consumeEngineStream(
        _ stream: AsyncThrowingStream<LocalChatEngineUpdate, Error>,
        for messageID: UUID,
        expectedConversationID: UUID?
    ) async throws {
        try await ChatStreamCoalescer.consume(stream: stream) { [weak self] batch in
            guard let self else { return }
            if let expectedConversationID, self.activeConversationID != expectedConversationID {
                return
            }
            self.applyStreamBatch(batch, for: messageID)
        }
        flushStreamBuffers(for: messageID)
    }

    private func applyStreamBatch(_ batch: ChatStreamBatch, for messageID: UUID) {
        if let thinking = batch.isThinking {
            pendingIsThinking = thinking
            if isThinking != thinking {
                isThinking = thinking
            }
        }
        if batch.clearPrefillProgress {
            prefillProgress = nil
        } else if let progress = batch.prefillProgress {
            prefillProgress = progress
        }

        let hasText = !batch.textDelta.isEmpty
        let hasReasoning = !batch.reasoningDelta.isEmpty
        if hasText || hasReasoning {
            if streamFirstChunkAt == nil {
                streamFirstChunkAt = .now
            }
            if let index = messages.firstIndex(where: { $0.id == messageID }) {
                if hasText {
                    messages[index].content.append(contentsOf: batch.textDelta)
                }
                if hasReasoning {
                    var currentReasoning = messages[index].reasoningContent ?? ""
                    currentReasoning.append(contentsOf: batch.reasoningDelta)
                    messages[index].reasoningContent = currentReasoning
                }
            }
            liveGeneratedCharacters += batch.textDelta.count
            approximateTokenEvents += max(batch.tokenEventCount, 1)

            if let first = streamFirstChunkAt {
                let elapsed = Date.now.timeIntervalSince(first)
                if elapsed >= 0.35, approximateTokenEvents >= 4 {
                    let measured = Double(approximateTokenEvents) / elapsed
                    liveTokensPerSecond = measured
                    recordThroughputSample(measured)
                }
            }

            #if os(iOS) && canImport(ActivityKit)
            liveActivityManager.update(
                phase: isThinking ? .thinking : .generating,
                generatedCharacters: liveGeneratedCharacters,
                tokensPerSecond: liveTokensPerSecond,
                conversationTitle: currentConversationTitle
            )
            #endif

            scheduleGenerationSave()
        } else if batch.tokenEventCount > 0 {
            approximateTokenEvents += batch.tokenEventCount
        }

        if let metrics = batch.metrics {
            set(metrics, on: messageID)
            if let tps = metrics.tokensPerSecond {
                liveTokensPerSecond = tps
                recordThroughputSample(tps)
            }
        }
        if let count = batch.contextTokenCount {
            contextTokenCount = count
        }
    }

    private func enqueueTextChunk(_ chunk: String, for messageID: UUID) {
        pendingTextBuffer.append(contentsOf: chunk)
        pendingCharCount += chunk.count
        approximateTokenEvents += 1
        if streamFirstChunkAt == nil {
            streamFirstChunkAt = .now
        }
        scheduleStreamFlush(for: messageID)
    }

    private func enqueueReasoningChunk(_ thought: String, for messageID: UUID) {
        pendingReasoningBuffer.append(contentsOf: thought)
        approximateTokenEvents += 1
        if streamFirstChunkAt == nil {
            streamFirstChunkAt = .now
        }
        scheduleStreamFlush(for: messageID)
    }

    private func scheduleStreamFlush(for messageID: UUID) {
        guard streamFlushTask == nil else { return }
        streamFlushTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.streamFlushTask = nil }
            try? await Task.sleep(for: .milliseconds(35))
            guard !Task.isCancelled else { return }
            self.flushStreamBuffers(for: messageID)
        }
    }

    private func flushStreamBuffers(for messageID: UUID) {
        let hasText = !pendingTextBuffer.isEmpty
        let hasReasoning = !pendingReasoningBuffer.isEmpty
        guard hasText || hasReasoning || isThinking != pendingIsThinking else { return }

        if isThinking != pendingIsThinking {
            isThinking = pendingIsThinking
        }

        if let index = messages.firstIndex(where: { $0.id == messageID }) {
            if hasText {
                messages[index].content.append(contentsOf: pendingTextBuffer)
                pendingTextBuffer.removeAll(keepingCapacity: true)
            }
            if hasReasoning {
                var currentReasoning = messages[index].reasoningContent ?? ""
                currentReasoning.append(contentsOf: pendingReasoningBuffer)
                messages[index].reasoningContent = currentReasoning
                pendingReasoningBuffer.removeAll(keepingCapacity: true)
            }
        } else {
            pendingTextBuffer.removeAll(keepingCapacity: false)
            pendingReasoningBuffer.removeAll(keepingCapacity: false)
        }

        if pendingCharCount > 0 {
            liveGeneratedCharacters += pendingCharCount
            pendingCharCount = 0
        }

        if let first = streamFirstChunkAt {
            let elapsed = Date.now.timeIntervalSince(first)
            if elapsed >= 0.35, approximateTokenEvents >= 4 {
                let measured = Double(approximateTokenEvents) / elapsed
                liveTokensPerSecond = measured
                recordThroughputSample(measured)
            }
        }


    #if os(iOS) && canImport(ActivityKit)
        liveActivityManager.update(
            phase: isThinking ? .thinking : .generating,
            generatedCharacters: liveGeneratedCharacters,
            tokensPerSecond: liveTokensPerSecond,
            conversationTitle: currentConversationTitle
        )
        #endif

        if hasText || hasReasoning {
            scheduleGenerationSave()
        }
    }

    private func set(_ metrics: GenerationMetrics, on messageID: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == messageID }) else { return }
        messages[index].generationMetrics = metrics
    }

    @discardableResult
    private func saveCurrentConversationIfNeeded() async -> Bool {
        guard messages.contains(where: { $0.role == .user }) else { return true }

        let savingConversationID = conversationID
        let savingCreatedAt = conversationCreatedAt
        let savingModelID = loadedModelID
        let savingModelName = loadedModelName
        let savingMessages = messages.filter { message in
            !(isGenerating && message.role == .assistant && message.content.isEmpty && (message.reasoningContent ?? "").isEmpty)
        }

        do {
            let existing = try await conversationStore.readConversation(id: savingConversationID)
            let conversation = LocalConversation(
                id: savingConversationID,
                title: existing?.title,
                createdAt: existing?.createdAt ?? savingCreatedAt,
                modelID: savingModelID ?? existing?.modelID,
                modelName: savingModelName ?? existing?.modelName,
                systemInstruction: currentSystemInstruction.isEmpty ? nil : currentSystemInstruction,
                isPinned: existing?.isPinned,
                projectName: existing?.projectName,
                messages: savingMessages
            )
            let savedConversation = try await conversationStore.save(conversation)
            if conversationID == savingConversationID {
                currentConversationTitle = savedConversation.title
            }
            upsertRecentConversation(savedConversation)
            if !isGenerating {
                publishWidgetSnapshot()
                if let onConversationSaved {
                    await onConversationSaved(savedConversation)
                }
            }
            return true
        } catch {
            if conversationID == savingConversationID {
                errorMessage = error.localizedDescription
            }
            return false
        }
    }

    private func upsertRecentConversation(_ conversation: LocalConversation) {
        if let index = recentConversations.firstIndex(where: { $0.id == conversation.id }) {
            recentConversations[index] = conversation
        } else {
            recentConversations.insert(conversation, at: 0)
        }
        recentConversations.sort {
            if $0.updatedAt != $1.updatedAt { return $0.updatedAt > $1.updatedAt }
            return $0.createdAt > $1.createdAt
        }
    }

    private func publishWidgetSnapshot(statusOverride: String? = nil) {
        let status: String
        if let statusOverride {
            status = statusOverride
        } else if isGenerating {
            status = isThinking ? String(localized: "Thinking") : String(localized: "Generating")
        } else if loadedModelID != nil {
            status = String(localized: "On Device")
        } else {
            status = String(localized: "Model Unloaded")
        }

        let recent = recentConversations.prefix(3).map {
            LocalMLXWidgetConversationSummary(
                id: $0.id,
                title: $0.title,
                updatedAt: $0.updatedAt,
                modelName: $0.modelName
            )
        }
        let snapshot = LocalMLXWidgetSnapshot(
            activeModelName: loadedModelName,
            modelStatus: status,
            isGenerating: isGenerating,
            lastTokensPerSecond: liveTokensPerSecond,
            loadedModelMemoryBytes: loadedModelMemoryBytes,
            recentConversations: recent,
            updatedAt: .now
        )
        let publisher = widgetPublisher
        Task {
            await publisher.enqueue(snapshot)
        }
    }

    private func message(withID id: UUID) -> ChatMessage? {
        messages.first(where: { $0.id == id })
    }

    private func removeMessage(withID id: UUID) {
        messages.removeAll(where: { $0.id == id })
    }

    private func removeEmptyAssistantMessage(withID id: UUID) {
        guard let message = message(withID: id),
              message.content.isEmpty,
              (message.reasoningContent ?? "").isEmpty
        else { return }
        removeMessage(withID: id)
    }

    private func finishGeneration() {
        isGenerating = false
        stopRequested = false
        #if os(iOS)
        if errorMessage == nil {
            IOSHaptics.notifySuccess()
        } else {
            IOSHaptics.notifyWarning()
        }
        #endif
        let waiters = generationCompletionWaiters
        generationCompletionWaiters.removeAll()
        for waiter in waiters {
            waiter.resume()
        }
    }

    private func waitForGenerationToFinish() async {
        guard isGenerating else { return }
        await withCheckedContinuation { continuation in
            generationCompletionWaiters.append(continuation)
        }
    }

    private func scheduleGenerationSave() {
        guard generationSaveTask == nil else { return }
        generationSaveTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.generationSaveTask = nil }
            do {
                try await Task.sleep(for: .seconds(12))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            _ = await self.saveCurrentConversationIfNeeded()
        }
    }

    private func recordThroughputSample(_ tokensPerSecond: Double) {
        guard tokensPerSecond.isFinite, tokensPerSecond > 0 else { return }
        let nextIndex = (liveThroughputSamples.last?.index ?? 0) + 1
        liveThroughputSamples.append(ThroughputSample(index: nextIndex, tokensPerSecond: tokensPerSecond))
        if liveThroughputSamples.count > 48 {
            liveThroughputSamples.removeFirst(liveThroughputSamples.count - 48)
        }
    }

    private func finishPendingGenerationSave() async {
        guard let generationSaveTask else { return }
        generationSaveTask.cancel()
        await generationSaveTask.value
        self.generationSaveTask = nil
    }
}

private enum LocalChatViewModelError: LocalizedError, Sendable {
    case modelNotLoaded

    var errorDescription: String? {
        switch self {
        case .modelNotLoaded:
            String(localized: "Load a local model before starting a conversation.")
        }
    }
}
