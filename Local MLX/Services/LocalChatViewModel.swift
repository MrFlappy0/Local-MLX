import Foundation
import Observation

nonisolated struct PendingMCPToolApproval: Identifiable, Equatable, Sendable {
    let id = UUID()
    let conversationID: UUID
    let assistantMessageID: UUID
    let originalUserPrompt: String
    let request: LocalMCPToolCallRequest
    let server: LocalMCPServerConfiguration
    let descriptor: LocalMCPToolDescriptor
}

enum LocalMLXPreferenceKeys {
    static let autoUnloadIntervalSeconds = "localMLX.autoUnloadIntervalSeconds"
}

enum ChatOperationState: Equatable, Sendable {
    enum Operation: Sendable {
        case modelLoad
        case generation
        case benchmark
        case modelUnload
    }

    case idle
    case loadingModel
    /// `isThinking` is a reasoning sub-state of generation: it exists only while generating,
    /// so it is cleared automatically when generation ends.
    case generating(isThinking: Bool)
    case benchmarking
    case unloadingModel
    case resettingConversation(stoppingGeneration: Bool)

    var isLoadingModel: Bool { self == .loadingModel }
    var isGenerating: Bool {
        if case .generating = self { return true }
        return self == .resettingConversation(stoppingGeneration: true)
    }
    var isThinking: Bool {
        if case .generating(let isThinking) = self { return isThinking }
        return false
    }
    var isBenchmarking: Bool { self == .benchmarking }
    var isUnloadingModel: Bool { self == .unloadingModel }
    var isResettingConversation: Bool {
        if case .resettingConversation = self { return true }
        return false
    }
    var isBusy: Bool { self != .idle }

    mutating func begin(_ operation: Operation) -> Bool {
        guard self == .idle else { return false }
        switch operation {
        case .modelLoad:
            self = .loadingModel
        case .generation:
            self = .generating(isThinking: false)
        case .benchmark:
            self = .benchmarking
        case .modelUnload:
            self = .unloadingModel
        }
        return true
    }

    /// Updates the reasoning sub-state. Ignored outside generation, so a late stream batch
    /// cannot leave a stale "Thinking" flag behind.
    mutating func setThinking(_ thinking: Bool) {
        guard case .generating = self else { return }
        self = .generating(isThinking: thinking)
    }

    mutating func beginReset(stoppingGeneration: Bool) -> Bool {
        switch (self, stoppingGeneration) {
        case (.idle, false), (.generating, true):
            self = .resettingConversation(stoppingGeneration: stoppingGeneration)
            return true
        default:
            return false
        }
    }

    mutating func finish(_ operation: Operation) {
        switch (operation, self) {
        case (.modelLoad, .loadingModel),
             (.benchmark, .benchmarking),
             (.modelUnload, .unloadingModel),
             (.generation, .generating):
            self = .idle
        case (.generation, .resettingConversation(stoppingGeneration: true)):
            self = .resettingConversation(stoppingGeneration: false)
        default:
            break
        }
    }

    mutating func finishReset() {
        guard isResettingConversation else { return }
        self = .idle
    }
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

    private(set) var messages: [ChatMessage] = [] {
        didSet {
            let nonEmpty = !messages.isEmpty
            if hasMessages != nonEmpty {
                hasMessages = nonEmpty
            }
        }
    }
    private(set) var hasMessages = false
    private(set) var operationState = ChatOperationState.idle
    var isLoadingModel: Bool { operationState.isLoadingModel }
    var isGenerating: Bool { operationState.isGenerating }
    var isThinking: Bool { operationState.isThinking }
    var isBenchmarking: Bool { operationState.isBenchmarking }
    var isUnloadingModel: Bool { operationState.isUnloadingModel }
    private(set) var activeExternalRequestCount = 0
    private(set) var errorMessage: String?
    private(set) var modelLoadError: String?
    private(set) var loadedModelID: UUID?
    private(set) var loadedModelName: String?
    private(set) var loadedModelKind: LocalModelKind = .text
    private(set) var conversationModelID: UUID?
    private(set) var conversationModelName: String?
    var isResettingConversation: Bool { operationState.isResettingConversation }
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
    private(set) var benchmarkProgressText: String?
    private(set) var recentConversations: [LocalConversation] = []
    private(set) var activeConversationID: UUID
    private(set) var activeToolWorkspaceID: UUID?
    private(set) var activeToolWorkspaceName: String?
    var isMCPToolsEnabled = false
    private(set) var availableMCPServers: [LocalMCPServerConfiguration] = []
    private(set) var availableMCPTools: [LocalMCPToolDescriptor] = []
    private(set) var pendingMCPApproval: PendingMCPToolApproval?
    private(set) var installedSkills: [LocalSkill] = []
    private(set) var activeSkillIDs: [UUID] = []

    var currentAutoUnloadIntervalSeconds: Int {
        storedAutoUnloadIntervalSeconds()
    }

    var hasOpenConversation: Bool {
        !messages.isEmpty
            || !currentSystemInstruction.isEmpty
            || conversationModelID != nil
            || conversationModelName != nil
    }

    var isBusy: Bool {
        operationState.isBusy || isServingExternalRequest
    }

    var onConversationSaved: (@Sendable (LocalConversation) async -> Void)?
    var onConversationDeleted: (@Sendable (UUID) async throws -> Void)?

    private let engine: LocalChatEngine
    private let conversationStore: LocalConversationStore
    private let skillStore: LocalSkillStore
    private let documentStore: LocalDocumentWorkspaceStore
    private let benchmarkHistoryStore: BenchmarkHistoryStore
    private let mcpClient: any LocalMCPServing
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
    @ObservationIgnored
    private(set) var needsEngineHistorySync = false
    @ObservationIgnored
    private var conversationSwitchGeneration: UInt64 = 0
    @ObservationIgnored
    private var openConversationTask: Task<Void, Never>?
    private var conversationID = UUID()
    private var conversationCreatedAt = Date.now
    private var generationSaveTask: Task<Void, Never>?
    private var stopRequested = false
    private var generationCompletionWaiters: [CheckedContinuation<Void, Never>] = []

    // Streaming coalescing state (~33ms batching via ChatStreamCoalescer)
    @ObservationIgnored
    private var pendingIsThinking = false
    @ObservationIgnored
    private var streamFirstChunkAt: Date?
    @ObservationIgnored
    private var lastThroughputSampleDate: Date = .distantPast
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
        conversationStore: LocalConversationStore = LocalConversationStore(),
        skillStore: LocalSkillStore = .shared,
        documentStore: LocalDocumentWorkspaceStore = .shared,
        benchmarkHistoryStore: BenchmarkHistoryStore = .shared,
        mcpClient: any LocalMCPServing = LocalMCPClientService.shared
    ) {
        let initialID = UUID()
        self.engine = engine
        self.conversationStore = conversationStore
        self.skillStore = skillStore
        self.documentStore = documentStore
        self.benchmarkHistoryStore = benchmarkHistoryStore
        self.mcpClient = mcpClient
        self.conversationID = initialID
        self.activeConversationID = initialID
        PlatformRuntimeMonitor.shared.onMemoryWarning = { [weak self] in
            Task { @MainActor [weak self] in
                await self?.handleMemoryWarning()
            }
        }
    }

    convenience init(previewModel: LocalModel, messages: [ChatMessage], tokensPerSecond: Double = 78.4) {
        let previewStoreURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalMLXPreview-\(UUID().uuidString)", isDirectory: true)
        self.init(conversationStore: LocalConversationStore(rootURL: previewStoreURL))
        self.loadedModelID = previewModel.id
        self.loadedModelName = previewModel.name
        self.loadedModelKind = previewModel.kind
        self.messages = messages
        self.hasMessages = !messages.isEmpty
        self.liveTokensPerSecond = tokensPerSecond
        self.loadedModelMemoryBytes = 2_480_000_000
        self.contextTokenCount = 412
        self.currentConversationTitle = "Swift 6 Concurrency Review"
    }

    convenience init(previewConversation: LocalConversation) {
        let previewStoreURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalMLXPreview-\(UUID().uuidString)", isDirectory: true)
        self.init(conversationStore: LocalConversationStore(rootURL: previewStoreURL))
        self.conversationID = previewConversation.id
        self.activeConversationID = previewConversation.id
        self.conversationCreatedAt = previewConversation.createdAt
        self.currentConversationTitle = previewConversation.title
        self.conversationModelID = previewConversation.modelID
        self.conversationModelName = previewConversation.modelName
        self.messages = previewConversation.messages
        self.hasMessages = !previewConversation.messages.isEmpty
        self.currentSystemInstruction = previewConversation.systemInstruction ?? ""
        self.liveTokensPerSecond = previewConversation.messages.last(where: { $0.role == .assistant })?.generationMetrics?.tokensPerSecond
        self.needsEngineHistorySync = true
    }

    func handleBackgroundTransition() async {
        await engine.trimCacheForBackground()
        await refreshMemorySnapshot()
    }

    func handleMemoryWarning() async {
        let shouldUnloadIfIdle = AppleSiliconHardwareProfile.current.isMobileDevice
            && operationState == .idle
            && !isServingExternalRequest
        let didUnload = await engine.handleMemoryPressure(unloadIfIdle: shouldUnloadIfIdle)
        if didUnload {
            if let activeModelRequest {
                unloadedModelRequest = activeModelRequest
            }
            autoUnloadTask?.cancel()
            autoUnloadTask = nil
            loadedModelID = nil
            loadedModelName = nil
            loadedModelKind = .text
            loadedModelMemoryBytes = nil
            contextTokenCount = nil
            lastModelLoadDuration = nil
            needsEngineHistorySync = !messages.isEmpty || !currentSystemInstruction.isEmpty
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
            modelLoadError = nil
            recordModelActivity()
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

        guard operationState.begin(.modelLoad) else {
            pendingModelLoad = request
            return
        }
        let isRestoringUnloadedModel = unloadedModelRequest?.modelID == request.modelID
            && unloadedModelRequest?.kind == request.kind
        let hasActiveTranscript = hasOpenConversation

        if !isRestoringUnloadedModel {
            guard await saveCurrentConversationIfNeeded() else {
                pendingModelLoad = request
                operationState.finish(.modelLoad)
                return
            }
            if !hasActiveTranscript {
                let nextID = UUID()
                conversationID = nextID
                activeConversationID = nextID
                conversationCreatedAt = .now
                currentConversationTitle = LocalConversation.untitledTitle
                conversationModelID = nil
                conversationModelName = nil
                currentSystemInstruction = ""
                contextTokenCount = nil
                messages = []
            }
        }

        autoUnloadTask?.cancel()
        autoUnloadTask = nil
        errorMessage = nil
        modelLoadError = nil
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
            if isRestoringUnloadedModel || !messages.isEmpty || !currentSystemInstruction.isEmpty {
                try await engine.restore(
                    history: messages,
                    instructions: currentSystemInstruction.isEmpty ? nil : currentSystemInstruction
                )
                contextTokenCount = await engine.contextTokenCount()
                needsEngineHistorySync = false
            } else {
                needsEngineHistorySync = false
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
            needsEngineHistorySync = !messages.isEmpty || !currentSystemInstruction.isEmpty
            modelLoadError = error.localizedDescription
        }

        operationState.finish(.modelLoad)

    #if os(iOS) && canImport(ActivityKit)
        liveActivityManager.endImmediately()
        #endif
        publishWidgetSnapshot()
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
        modelLoadError = nil
        recordModelActivity()

        if needsEngineHistorySync {
            do {
                try await engine.restore(
                    history: messages,
                    instructions: currentSystemInstruction.isEmpty ? nil : currentSystemInstruction
                )
                needsEngineHistorySync = false
            } catch {
                errorMessage = error.localizedDescription
                return
            }
        }

        if conversationModelID == nil, messages.isEmpty {
            conversationModelID = loadedModelID
            conversationModelName = loadedModelName
        }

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

        guard operationState.beginReset(stoppingGeneration: false) else { return }
        let previousMessages = messages
        pendingMCPApproval = nil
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

        do {
            // Seed ChatSession strictly with turns before `userIndex` so the edited user prompt is not duplicated.
            try await engine.restore(history: historyBeforeUser, instructions: currentSystemInstruction)
            needsEngineHistorySync = false
            operationState.finishReset()
            await generateResponse(for: editedUserMessage, settings: settings)
        } catch {
            messages = previousMessages
            errorMessage = error.localizedDescription
            await restoreEngineHistoryAfterRollback(previousMessages)
            operationState.finishReset()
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

        guard operationState.beginReset(stoppingGeneration: false) else { return }
        let userIndex = assistantIndex - 1
        pendingMCPApproval = nil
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

        do {
            // Seed ChatSession strictly before `userIndex` so `targetUserMessage` is sent once.
            try await engine.restore(history: historyBeforeUser, instructions: currentSystemInstruction)
            needsEngineHistorySync = false
            operationState.finishReset()
            await generateResponse(
                for: targetUserMessage,
                settings: settings,
                existingVersions: preservedVersions,
                rollbackMessages: previousMessages
            )
        } catch {
            messages = previousMessages
            errorMessage = error.localizedDescription
            await restoreEngineHistoryAfterRollback(previousMessages)
            operationState.finishReset()
        }
    }

    /// Re-seeds the engine after a rollback. A failure is surfaced and the engine is flagged for
    /// resynchronization, so the next send rebuilds its context from `messages` instead of diverging.
    func restoreEngineHistoryAfterRollback(_ history: [ChatMessage]) async {
        do {
            try await engine.restore(history: history, instructions: currentSystemInstruction)
            needsEngineHistorySync = false
        } catch {
            needsEngineHistorySync = true
            let notice = String(localized: "The conversation context could not be restored. It will be resynchronized before your next message.")
            errorMessage = [errorMessage, notice].compactMap { $0 }.joined(separator: "\n")
        }
    }

    /// Persists a benchmark result. The result stays visible even if history saving fails.
    private func saveBenchmarkEntry(_ result: ModelBenchmarkResult) async {
        do {
            _ = try await benchmarkHistoryStore.append(BenchmarkHistoryEntry(result: result))
        } catch {
            errorMessage = String(localized: "The benchmark result could not be saved to history.")
        }
    }

    /// Switches an assistant turn between previously generated branch versions (1/2, 2/2, etc.).
    func selectMessageVersion(messageID: UUID, index: Int) async {
        guard !isBusy,
              let messageIndex = messages.firstIndex(where: { $0.id == messageID && $0.role == .assistant }),
              let versions = messages[messageIndex].versions,
              versions.indices.contains(index)
        else { return }

        guard operationState.beginReset(stoppingGeneration: false) else { return }
        defer { operationState.finishReset() }

        let previousMessage = messages[messageIndex]
        let version = versions[index]
        messages[messageIndex].content = version.content
        messages[messageIndex].reasoningContent = version.reasoningContent
        messages[messageIndex].generationMetrics = version.generationMetrics
        messages[messageIndex].activeVersionIndex = index

        if loadedModelID != nil {
            do {
                try await engine.restore(history: messages, instructions: currentSystemInstruction)
                needsEngineHistorySync = false
            } catch {
                messages[messageIndex] = previousMessage
                errorMessage = error.localizedDescription
                return
            }
        } else {
            needsEngineHistorySync = true
        }
        _ = await saveCurrentConversationIfNeeded()
    }

    func setActiveToolWorkspace(id: UUID?, name: String?) {
        activeToolWorkspaceID = id
        activeToolWorkspaceName = name
    }

    func refreshMCPTools() async {
        let servers = ((try? await mcpClient.servers()) ?? []).filter(\.isEnabled)
        availableMCPServers = servers
        var collected: [LocalMCPToolDescriptor] = []
        for server in servers {
            if let tools = try? await mcpClient.discoverTools(for: server) {
                collected.append(contentsOf: tools)
            }
        }
        availableMCPTools = collected
    }

    func refreshSkills() async {
        if let loaded = try? await skillStore.load() {
            installedSkills = loaded
            let enabledIDs = Set(loaded.filter(\.isEnabled).map(\.id))
            activeSkillIDs = activeSkillIDs.filter { enabledIDs.contains($0) }
        }
    }

    func activeSkillsForCurrentConversation() -> [LocalSkill] {
        let activeSet = Set(activeSkillIDs)
        return installedSkills.filter { $0.isEnabled && activeSet.contains($0.id) }
    }

    func skillContextBudget() -> LocalSkillPromptBudgetResult {
        LocalSkillContextBudget.buildPromptAddendum(for: activeSkillsForCurrentConversation())
    }

    func toggleConversationSkill(_ skillID: UUID) async {
        if let index = activeSkillIDs.firstIndex(of: skillID) {
            activeSkillIDs.remove(at: index)
        } else if installedSkills.contains(where: { $0.id == skillID && $0.isEnabled }) {
            activeSkillIDs.append(skillID)
        } else {
            return
        }
        needsEngineHistorySync = true
        _ = await saveCurrentConversationIfNeeded()
    }

    func clearConversationSkills() async {
        guard !activeSkillIDs.isEmpty else { return }
        activeSkillIDs = []
        needsEngineHistorySync = true
        _ = await saveCurrentConversationIfNeeded()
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
              approval.conversationID == conversationID,
              !isGenerating, !isLoadingModel, !isBenchmarking, !isServingExternalRequest, !isUnloadingModel, !isResettingConversation
        else { return }
        guard operationState.begin(.generation) else { return }
        pendingMCPApproval = nil

        pendingIsThinking = false
        prefillProgress = nil
        errorMessage = nil

        defer {
            finishGeneration()
            publishWidgetSnapshot()
        }

        let toolResultText: String
        do {
            toolResultText = try await mcpClient.callTool(
                name: approval.request.toolName,
                arguments: approval.request.decodedArguments(),
                on: approval.server,
                userApproved: true
            )
        } catch {
            if approval.conversationID == conversationID {
                errorMessage = error.localizedDescription
            }
            return
        }

        guard approval.conversationID == conversationID, !stopRequested else {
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
            try await consumeEngineStream(stream, for: assistantMessageID, expectedConversationID: approval.conversationID)
            if approval.conversationID == conversationID {
                _ = await saveCurrentConversationIfNeeded()
            }
        } catch is CancellationError {
            if approval.conversationID == conversationID, !stopRequested {
                errorMessage = String(localized: "Generation was cancelled; any partial response may be incomplete.")
            }
        } catch {
            if approval.conversationID == conversationID {
                errorMessage = error.localizedDescription
            }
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
            modelID: conversationModelID ?? loadedModelID,
            modelName: conversationModelName ?? loadedModelName,
            systemInstruction: currentSystemInstruction.isEmpty ? nil : currentSystemInstruction,
            activeSkillIDs: activeSkillIDs.isEmpty ? nil : activeSkillIDs,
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

        guard operationState.begin(.benchmark) else { return nil }
        benchmarkProgressText = String(localized: "Running benchmark…")
        errorMessage = nil
        autoUnloadTask?.cancel()
        autoUnloadTask = nil
        defer {
            operationState.finish(.benchmark)
            benchmarkProgressText = nil
            recordModelActivity()
        }

        do {
            let result = try await engine.runBenchmark(modelName: modelName, settings: settings)
            lastBenchmarkResult = result
            await saveBenchmarkEntry(result)
            await refreshMemorySnapshot()
            return result
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// Runs a controlled 5-profile suite (1 warm-up + 3 measured runs per profile) through the production engine.
    @discardableResult
    func runReproducibleBenchmarkSuite(
        settings: GenerationSettings = .default,
        targetTokens: Int = 512,
        profiles: [MLXPerformanceProfile] = MLXPerformanceProfile.allCases
    ) async -> [ModelBenchmarkResult] {
        guard !isLoadingModel,
              !isGenerating,
              !isBenchmarking,
              !isServingExternalRequest,
              !isUnloadingModel,
              !isResettingConversation
        else { return [] }

        guard let modelName = loadedModelName else {
            errorMessage = String(localized: "Load a local model before running a benchmark.")
            return []
        }

        guard operationState.begin(.benchmark) else { return [] }
        errorMessage = nil
        autoUnloadTask?.cancel()
        autoUnloadTask = nil
        defer {
            operationState.finish(.benchmark)
            benchmarkProgressText = nil
            recordModelActivity()
        }

        let sustainedPrompt = """
        Write a detailed 1,000-word explanation of how artificial intelligence works, covering neural networks, transformers, training, inference, memory management and GPU acceleration. Use complete paragraphs and do not summarize prematurely.
        """
        var summaryResults: [ModelBenchmarkResult] = []
        for (index, profile) in profiles.enumerated() {
            benchmarkProgressText = String(
                localized: "Benchmarking \(profile.displayTitle) (\(index + 1)/\(profiles.count))…"
            )
            var profileSettings = settings
            profileSettings.performanceProfile = profile
            do {
                // Warm-up run excluded from measured median.
                _ = try await engine.runBenchmark(
                    modelName: modelName,
                    settings: profileSettings,
                    targetTokens: min(targetTokens, 64),
                    isWarmRun: false,
                    prompt: sustainedPrompt
                )
                let suite = try await engine.runBenchmarkSuite(
                    modelName: modelName,
                    settings: profileSettings,
                    runs: 3,
                    targetTokens: targetTokens,
                    prompt: sustainedPrompt
                )
                if let medianTPS = suite.medianGenerationTPS,
                   let representative = suite.runs.min(by: {
                       abs(($0.generationTokensPerSecond ?? 0) - medianTPS)
                           < abs(($1.generationTokensPerSecond ?? 0) - medianTPS)
                   }) ?? suite.runs.last {
                    summaryResults.append(representative)
                    lastBenchmarkResult = representative
                    await saveBenchmarkEntry(representative)
                }
            } catch {
                errorMessage = error.localizedDescription
                break
            }
        }
        await refreshMemorySnapshot()
        return summaryResults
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
                needsEngineHistorySync = false
            } catch {
                errorMessage = error.localizedDescription
                return
            }
            contextTokenCount = nil
        } else {
            needsEngineHistorySync = true
        }
        currentSystemInstruction = trimmed
        _ = await saveCurrentConversationIfNeeded()
    }

    /// Deletes a conversation from local history and resets the active chat if it was open.
    func deleteConversation(_ conversation: LocalConversation) async {
        do {
            let updatedSnapshot = try await conversationStore.delete(id: conversation.id)
            recentConversations = updatedSnapshot.conversations
            var syncError: String?
            if let onConversationDeleted {
                do {
                    try await onConversationDeleted(conversation.id)
                } catch {
                    syncError = String(
                        localized: "The conversation was deleted on this device, but its deletion could not be synced to iCloud: \(error.localizedDescription)"
                    )
                }
            }
            if conversation.id == conversationID {
                await newConversation()
            } else {
                publishWidgetSnapshot()
            }
            if let syncError {
                errorMessage = syncError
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
            if let onConversationSaved {
                await onConversationSaved(updated)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func togglePin(for conversation: LocalConversation) async {
        do {
            let updated = try await conversationStore.setPinned(!conversation.pinned, id: conversation.id)
            upsertRecentConversation(updated)
            publishWidgetSnapshot()
            if let onConversationSaved {
                await onConversationSaved(updated)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setProjectName(_ projectName: String?, for conversation: LocalConversation) async {
        do {
            let updated = try await conversationStore.setProjectName(projectName, id: conversation.id)
            upsertRecentConversation(updated)
            publishWidgetSnapshot()
            if let onConversationSaved {
                await onConversationSaved(updated)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Assigns a project and, if the project has an instruction and the chat has none, applies it.
    func assignProject(_ projectName: String?, instruction: String, for conversation: LocalConversation) async {
        let name = projectName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let errorBeforeAssign = errorMessage
        await setProjectName(projectName, for: conversation)
        // Store the project instruction only once the chat is saved under that project.
        guard errorMessage == errorBeforeAssign, !name.isEmpty else { return }
        let store = ProjectInstructionStore()
        store.setInstruction(instruction, for: name)
        guard let projectInstruction = store.instruction(for: name) else { return }
        if conversation.id == activeConversationID {
            if currentSystemInstruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                await updateSystemInstruction(projectInstruction)
            }
        } else {
            do {
                let updated = try await conversationStore.applyDefaultSystemInstruction(projectInstruction, id: conversation.id)
                upsertRecentConversation(updated)
                if let onConversationSaved { await onConversationSaved(updated) }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func resolveConflictCopy(_ conversation: LocalConversation) async {
        do {
            let updated = try await conversationStore.clearSyncConflictMarker(id: conversation.id)
            upsertRecentConversation(updated)
            publishWidgetSnapshot()
            if let onConversationSaved {
                await onConversationSaved(updated)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Serves an external local API request without changing the visible conversation or its history.
    func streamExternalCompletion(
        messages: [LocalAPIMessage],
        settings: GenerationSettings
    ) async throws -> AsyncThrowingStream<String, Error> {
        let eventStream = try await streamExternalCompletionEvents(messages: messages, settings: settings)
        let (stream, continuation) = AsyncThrowingStream<String, Error>.makeStream()
        let task = Task.detached(priority: .userInitiated) {
            do {
                for try await event in eventStream {
                    try Task.checkCancellation()
                    if case .text(let chunk) = event {
                        continuation.yield(chunk)
                    }
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { @Sendable termination in
            if case .cancelled = termination {
                task.cancel()
            }
        }
        return stream
    }

    /// Serves an external local API request with finish reasons and token usage events.
    func streamExternalCompletionEvents(
        messages: [LocalAPIMessage],
        settings: GenerationSettings
    ) async throws -> AsyncThrowingStream<LocalExternalCompletionEvent, Error> {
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
            let modelStream = try await engine.streamExternalCompletionEvents(messages: messages, settings: settings)
            let (stream, continuation) = AsyncThrowingStream<LocalExternalCompletionEvent, Error>.makeStream()
            let forwardingTask = Task.detached(priority: .userInitiated) { [weak self] in
                defer {
                    Task { @MainActor [weak self] in
                        await self?.engine.stopExternalGeneration()
                        self?.finishExternalRequest()
                    }
                }
                do {
                    for try await event in modelStream {
                        try Task.checkCancellation()
                        continuation.yield(event)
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
                    _ = await self.performUnloadModel(cancellingAutoUnloadTimer: false)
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
        await performUnloadModel(cancellingAutoUnloadTimer: true)
    }

    private func performUnloadModel(cancellingAutoUnloadTimer: Bool) async -> Bool {
        guard !isLoadingModel,
              !isGenerating,
              !isBenchmarking,
              !isServingExternalRequest,
              !isUnloadingModel,
              !isResettingConversation
        else { return false }
        guard loadedModelID != nil else { return true }

        guard operationState.begin(.modelUnload) else { return false }
        if cancellingAutoUnloadTimer {
            autoUnloadTask?.cancel()
        }
        autoUnloadTask = nil
        defer { operationState.finish(.modelUnload) }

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
        needsEngineHistorySync = !messages.isEmpty || !currentSystemInstruction.isEmpty
        gpuMemorySnapshot = await engine.memorySnapshot()
        publishWidgetSnapshot()
        return true
    }

    private func generateResponse(
        for userMessage: ChatMessage,
        settings: GenerationSettings,
        existingVersions: [ChatMessageVersion]? = nil,
        rollbackMessages: [ChatMessage]? = nil
    ) async {
        guard !isGenerating, !isBenchmarking, !isLoadingModel, !isServingExternalRequest, !isUnloadingModel, !isResettingConversation,
              operationState.begin(.generation)
        else { return }
        pendingIsThinking = false
        prefillProgress = nil
        liveTokensPerSecond = nil
        liveThroughputSamples = []
        liveGeneratedCharacters = 0
        streamFirstChunkAt = nil
        approximateTokenEvents = 0
        autoUnloadTask?.cancel()
        autoUnloadTask = nil
        contextTokenCount = nil
        pendingMCPApproval = nil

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
            let skillBudget = skillContextBudget()
            if !skillBudget.addendumText.isEmpty {
                effectiveInstruction = effectiveInstruction.isEmpty
                    ? skillBudget.addendumText
                    : "\(effectiveInstruction)\n\n\(skillBudget.addendumText)"
            }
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

            // Bounded multi-step agentic tool loop (up to 4 sequential Workspace RAG + MCP hops).
            for _ in 0..<4 {
                guard !stopRequested,
                      activeConversationID == conversationID,
                      let currentAssistant = message(withID: assistantMessageID)
                else { break }

                if let workspaceID = activeToolWorkspaceID,
                   let workspaceName = activeToolWorkspaceName,
                   let toolRequest = LocalToolCallParser.parse(currentAssistant.content) {
                    let retrieved = (try? await documentStore.retrievedAttachments(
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
                          let mcpRequest = LocalToolCallParser.parseMCPCall(currentAssistant.content, availableTools: availableMCPTools),
                          let descriptor = availableMCPTools.first(where: { $0.name == mcpRequest.toolName }),
                          let server = availableMCPServers.first(where: { $0.id == descriptor.serverID }) {
                    let approval = PendingMCPToolApproval(
                        conversationID: activeConversationID,
                        assistantMessageID: assistantMessageID,
                        originalUserPrompt: userMessage.content,
                        request: mcpRequest,
                        server: server,
                        descriptor: descriptor
                    )
                    if !descriptor.requiresExplicitConfirmation {
                        let toolResultText = try await mcpClient.callTool(
                            name: mcpRequest.toolName,
                            arguments: mcpRequest.decodedArguments(),
                            on: server,
                            userApproved: true
                        )
                        guard !stopRequested, activeConversationID == conversationID else { break }
                        if let idx = messages.firstIndex(where: { $0.id == assistantMessageID }) {
                            messages[idx].content = "<tool_result>\n\(toolResultText)\n</tool_result>\n\n"
                            messages[idx].reasoningContent = nil
                            messages[idx].generationMetrics = nil
                        }
                        let followUpPrompt = LocalToolCallParser.mcpToolResultPrompt(
                            originalUserPrompt: userMessage.content,
                            toolName: mcpRequest.toolName,
                            resultText: toolResultText
                        )
                        let mcpStream = try await engine.streamResponse(to: followUpPrompt, settings: settings)
                        try await consumeEngineStream(mcpStream, for: assistantMessageID, expectedConversationID: activeConversationID)
                        try Task.checkCancellation()
                    } else {
                        pendingMCPApproval = approval
                        break
                    }
                } else {
                    break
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
            if activeConversationID == conversationID {
                removeEmptyAssistantMessage(withID: assistantMessageID)
                if !stopRequested {
                    errorMessage = String(
                        localized: "Generation was cancelled; any partial response may be incomplete."
                    )
                }
            }
        } catch {
            if activeConversationID == conversationID {
                removeEmptyAssistantMessage(withID: assistantMessageID)
                errorMessage = error.localizedDescription
            }
        }

        operationState.setThinking(false)
        pendingIsThinking = false
        prefillProgress = nil

        await finishPendingGenerationSave()
        if let rollbackMessages,
           activeConversationID == conversationID,
           message(withID: assistantMessageID) == nil {
            messages = rollbackMessages
            needsEngineHistorySync = true
        }
        let finalMessage = message(withID: assistantMessageID)
        let finalChars = finalMessage?.content.count ?? liveGeneratedCharacters
        let finalTPS = finalMessage?.generationMetrics?.tokensPerSecond ?? liveTokensPerSecond

        _ = await saveCurrentConversationIfNeeded(isFinalSave: true)
        finishGeneration()
        await refreshMemorySnapshot()

        #if os(iOS) && canImport(ActivityKit)
        liveActivityManager.finish(
            generatedCharacters: finalChars,
            tokensPerSecond: finalTPS,
            conversationTitle: currentConversationTitle
        )
        #endif
        publishWidgetSnapshot()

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

        conversationSwitchGeneration &+= 1
        openConversationTask?.cancel()
        openConversationTask = nil
        guard operationState.beginReset(stoppingGeneration: isGenerating) else { return }
        pendingMCPApproval = nil
        if isGenerating {
            stopRequested = true
            await engine.stopGeneration()
            await waitForGenerationToFinish()
        }
        guard await saveCurrentConversationIfNeeded() else {
            operationState.finishReset()
            return
        }
        pendingConversationRestoreID = nil
        errorMessage = nil
        modelLoadError = nil

        var resetSucceeded = true
        if loadedModelID != nil {
            do {
                try await engine.reset()
            } catch {
                await waitForGenerationToFinish()
                errorMessage = error.localizedDescription
                resetSucceeded = false
            }
        }

        if resetSucceeded {
            messages = []
            let nextID = UUID()
            conversationID = nextID
            activeConversationID = nextID
            conversationCreatedAt = .now
            currentConversationTitle = LocalConversation.untitledTitle
            conversationModelID = nil
            conversationModelName = nil
            currentSystemInstruction = ""
            activeSkillIDs = []
            contextTokenCount = nil
            liveTokensPerSecond = nil
            liveGeneratedCharacters = 0
            prefillProgress = nil
            needsEngineHistorySync = false
        }
        operationState.finishReset()
        publishWidgetSnapshot()
        await loadPendingModelIfPossible()
    }

    /// Schedules opening a saved conversation immediately without loading an MLX model.
    func queueRestore(_ conversation: LocalConversation) {
        conversationSwitchGeneration &+= 1
        let switchToken = conversationSwitchGeneration
        openConversationTask?.cancel()
        openConversationTask = Task { @MainActor [weak self] in
            await self?.performOpenConversation(conversation, switchToken: switchToken)
        }
    }

    /// Opens a saved conversation immediately regardless of whether any model is loaded or installed.
    func openConversation(_ conversation: LocalConversation) async {
        conversationSwitchGeneration &+= 1
        let switchToken = conversationSwitchGeneration
        openConversationTask?.cancel()
        openConversationTask = nil
        await performOpenConversation(conversation, switchToken: switchToken)
    }

    /// Opens a saved conversation by ID without loading an MLX model.
    func openConversation(id: UUID) async {
        conversationSwitchGeneration &+= 1
        let switchToken = conversationSwitchGeneration
        openConversationTask?.cancel()
        openConversationTask = nil
        do {
            guard let conversation = try await conversationStore.readConversation(id: id) else {
                guard conversationSwitchGeneration == switchToken else { return }
                errorMessage = String(localized: "This conversation is no longer available in local history.")
                return
            }
            await performOpenConversation(conversation, switchToken: switchToken)
        } catch {
            guard conversationSwitchGeneration == switchToken else { return }
            errorMessage = error.localizedDescription
        }
    }

    func restorePendingConversationIfPossible() async {
        guard let requestedConversationID = pendingConversationRestoreID else { return }
        pendingConversationRestoreID = nil
        await openConversation(id: requestedConversationID)
    }

    private func performOpenConversation(_ conversation: LocalConversation, switchToken: UInt64) async {
        guard conversationSwitchGeneration == switchToken else { return }

        pendingMCPApproval = nil
        if isGenerating {
            stopRequested = true
            await engine.stopGeneration()
            await waitForGenerationToFinish()
            guard conversationSwitchGeneration == switchToken else { return }
        }

        if conversationID != conversation.id {
            _ = await saveCurrentConversationIfNeeded()
            guard conversationSwitchGeneration == switchToken else { return }
        }

        let resolvedConversation: LocalConversation
        if let stored = try? await conversationStore.readConversation(id: conversation.id) {
            resolvedConversation = stored
        } else {
            resolvedConversation = conversation
        }
        guard conversationSwitchGeneration == switchToken else { return }

        conversationID = resolvedConversation.id
        activeConversationID = resolvedConversation.id
        conversationCreatedAt = resolvedConversation.createdAt
        currentConversationTitle = resolvedConversation.title
        conversationModelID = resolvedConversation.modelID
        conversationModelName = resolvedConversation.modelName
        messages = resolvedConversation.messages
        currentSystemInstruction = resolvedConversation.systemInstruction ?? ""
        activeSkillIDs = resolvedConversation.activeSkillIDs ?? []
        contextTokenCount = nil
        liveTokensPerSecond = resolvedConversation.messages.last(where: { $0.role == .assistant })?.generationMetrics?.tokensPerSecond
        liveGeneratedCharacters = 0
        prefillProgress = nil
        pendingConversationRestoreID = nil
        errorMessage = nil
        modelLoadError = nil
        needsEngineHistorySync = true
        publishWidgetSnapshot()
    }

    func reportError(_ message: String) {
        errorMessage = message
    }

    func clearError() {
        errorMessage = nil
    }

    func reportModelLoadError(_ message: String) {
        modelLoadError = message
    }

    func clearModelLoadError() {
        modelLoadError = nil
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
    }

    private func applyStreamBatch(_ batch: ChatStreamBatch, for messageID: UUID) {
        if let thinking = batch.isThinking {
            pendingIsThinking = thinking
            operationState.setThinking(thinking)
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
            let targetIndex: Int? = if messages.last?.id == messageID {
                messages.index(before: messages.endIndex)
            } else {
                messages.firstIndex(where: { $0.id == messageID })
            }
            if let index = targetIndex {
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

    private func set(_ metrics: GenerationMetrics, on messageID: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == messageID }) else { return }
        messages[index].generationMetrics = metrics
    }

    @discardableResult
    private func saveCurrentConversationIfNeeded(isFinalSave: Bool = false) async -> Bool {
        guard messages.contains(where: { $0.role == .user }) else { return true }

        let savingConversationID = conversationID
        let savingCreatedAt = conversationCreatedAt
        let savingModelID = conversationModelID ?? loadedModelID
        let savingModelName = conversationModelName ?? loadedModelName
        let savingInstruction = currentSystemInstruction
        let savingSkillIDs = activeSkillIDs
        let isStillGenerating = isGenerating && !isFinalSave
        let savingMessages = messages.filter { message in
            !(isStillGenerating && message.role == .assistant && message.content.isEmpty && (message.reasoningContent ?? "").isEmpty)
        }

        do {
            let existing = try await conversationStore.readConversation(id: savingConversationID)
            let conversation = LocalConversation(
                id: savingConversationID,
                title: existing?.title,
                createdAt: existing?.createdAt ?? savingCreatedAt,
                modelID: existing?.modelID ?? savingModelID,
                modelName: existing?.modelName ?? savingModelName,
                systemInstruction: savingInstruction.isEmpty ? nil : savingInstruction,
                isPinned: existing?.isPinned,
                projectName: existing?.projectName,
                activeSkillIDs: savingSkillIDs.isEmpty ? nil : savingSkillIDs,
                messages: savingMessages
            )
            let savedConversation = try await conversationStore.save(conversation)
            if conversationID == savingConversationID {
                currentConversationTitle = savedConversation.title
            }
            upsertRecentConversation(savedConversation)
            if !isGenerating || isFinalSave {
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
        operationState.finish(.generation)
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
        let now = Date.now
        guard now.timeIntervalSince(lastThroughputSampleDate) >= 0.25 else { return }
        lastThroughputSampleDate = now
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
