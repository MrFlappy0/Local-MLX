import OSLog
import Foundation
import Observation

@MainActor
@Observable
final class LocalChatViewModel {
    static let logger = Logger(subsystem: "com.theonoel.LocalMLX", category: "Chat")
    struct ModelLoadRequest: Sendable {
        let modelID: UUID
        let name: String
        let directoryURL: URL
        let kind: LocalModelKind
        let performanceProfile: MLXPerformanceProfile
        let draftModelURL: URL?
        let draftModelEstimatedBytes: Int
        let initialSettings: GenerationSettings?
    }

    /// What the model load in flight is doing, shown by the chat screen.
    struct ModelLoadProgress: Equatable, Sendable {
        enum Phase: Sendable {
            case preparing
            case readingModel
            case warmingUp
            case restoringConversation
        }

        let modelName: String
        var phase = Phase.preparing
        var isCancellable: Bool
        var isCancelling = false
    }

    /// Kept apart so that a view showing them is not redrawn by every fragment of a reply.
    private(set) var lastReplyMetrics: GenerationMetrics?
    var messages: [ChatMessage] = [] {
        didSet {
            let nonEmpty = !messages.isEmpty
            if hasMessages != nonEmpty {
                hasMessages = nonEmpty
            }
            let metrics = messages.last(where: { $0.role == .assistant })?.generationMetrics
            if lastReplyMetrics != metrics {
                lastReplyMetrics = metrics
            }
        }
    }
    private(set) var hasMessages = false
    /// The open chat is never written to history, synced, exported or remembered.
    var isPrivateChat = false
    /// True while the turn being answered will be read aloud.
    @ObservationIgnored var repliesAreSpoken = false
    /// Searches the web with each message before answering. Off by default, per chat.
    var isWebSearchEnabled = false
    var isSearchingWeb = false
    @ObservationIgnored
    var webSearchTask: Task<[WebSearchResult], Error>?
    /// Writes the search words of a follow-up before the search.
    @ObservationIgnored
    var queryRewriteTask: Task<String, Error>?
    /// Stands for the older messages of a chat too long for the model. Never saved.
    var contextSummary: ContextSummary?
    var isSummarizingContext = false
    @ObservationIgnored
    var summaryTask: Task<String, Error>?
    var operationState = ChatOperationState.idle
    var isLoadingModel: Bool { operationState.isLoadingModel }
    var isGenerating: Bool { operationState.isGenerating }
    var isThinking: Bool { operationState.isThinking }
    var isBenchmarking: Bool { operationState.isBenchmarking }
    var isUnloadingModel: Bool { operationState.isUnloadingModel }
    var activeExternalRequestCount = 0
    var errorMessage: String?
    var modelLoadError: String?
    var modelLoadProgress: ModelLoadProgress?
    var loadedModelID: UUID? {
        didSet {
            guard isAppleModelLoaded else { return }
            // The text tool protocol is only supported by downloaded models.
            isMCPToolsEnabled = false
            activeToolWorkspaceID = nil
            activeToolWorkspaceName = nil
        }
    }
    var isAppleModelLoaded: Bool { loadedModelID == LocalModel.appleIntelligenceID }
    var loadedModelName: String?
    var loadedModelKind: LocalModelKind = .text
    var conversationModelID: UUID?
    var conversationModelName: String?
    var isResettingConversation: Bool { operationState.isResettingConversation }
    var currentConversationTitle = LocalConversation.untitledTitle
    var currentSystemInstruction = ""
    var contextTokenCount: Int?

    // Live MLX performance telemetry
    var liveTokensPerSecond: Double?
    var liveThroughputSamples: [ThroughputSample] = []
    var liveGeneratedCharacters = 0
    var prefillProgress: Double?
    var loadedModelMemoryBytes: Int?
    var lastModelLoadDuration: TimeInterval?
    var gpuMemorySnapshot: MLXMemorySnapshot?
    var lastBenchmarkResult: ModelBenchmarkResult?
    var benchmarkProgressText: String?
    var recentConversations: [ConversationSummary] = []
    var activeConversationID: UUID
    var activeToolWorkspaceID: UUID? {
        didSet {
            if activeToolWorkspaceID != nil, isAppleModelLoaded { activeToolWorkspaceID = nil }
        }
    }
    var activeToolWorkspaceName: String?
    var isMCPToolsEnabled = false {
        didSet {
            if isMCPToolsEnabled, isAppleModelLoaded { isMCPToolsEnabled = false }
        }
    }
    var availableMCPServers: [LocalMCPServerConfiguration] = []
    var availableMCPTools: [LocalMCPToolDescriptor] = []
    /// Enabled servers that did not list their tools at the last refresh.
    var unansweredMCPServers: [String] = []
    /// What is remembered about the user, loaded before each reply.
    var memories: [MemoryEntry] = []
    /// The facts given to the model for the latest reply.
    var memoriesUsed: [MemoryEntry] = []
    /// The fact just captured from a message, offered for undo.
    var newlyRemembered: MemoryEntry?
    /// Where each fact saved since launch went, for its Undo button.
    @ObservationIgnored var rememberedIn: [UUID: LocalMemoryStore] = [:]
    var pendingMCPApproval: PendingMCPToolApproval?
    var installedSkills: [LocalSkill] = []
    var activeSkillIDs: [UUID] = []
    /// Project of a chat not saved yet; its stored copy holds it afterwards.
    @ObservationIgnored
    var pendingProjectName: String?
    @ObservationIgnored
    var projectWorkspaceOverride: ProjectWorkspaceOverride?
    @ObservationIgnored
    var projectInstructionStore = ProjectInstructionStore()
    @ObservationIgnored
    var projectSetupStore = ProjectSetupStore()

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

    /// The parts of the open chat that its stored copy holds.
    struct PersistedConversationState: Equatable {
        let id: UUID
        let messages: [ChatMessage]
        let systemInstruction: String
        let activeSkillIDs: [UUID]
    }

    @ObservationIgnored
    var persistedState: PersistedConversationState?
    /// The messages last read from or written to the open chat's file. A different file means
    /// something else wrote it, and saving over it would lose that version.
    @ObservationIgnored
    var storedMessages: [ChatMessage]?
    /// Date of the copy each save replaced, so sync can tell when another device wrote in between.
    @ObservationIgnored
    var saveBaselines: [UUID: Date] = [:]

    var onConversationSaved: (@Sendable (LocalConversation) async -> Void)?
    var onConversationDeleted: (@Sendable (UUID) async throws -> Void)?

    let engine: any ChatEngine
    let conversationStore: LocalConversationStore
    let skillStore: LocalSkillStore
    let documentStore: LocalDocumentWorkspaceStore
    let benchmarkHistoryStore: BenchmarkHistoryStore
    let mcpClient: any LocalMCPServing
    let webSearch: any WebSearching
    @ObservationIgnored
    let automaticWebSearch: @Sendable () -> Bool
    @ObservationIgnored
    let agentProfile: @Sendable () -> AgentProfile
    @ObservationIgnored
    let loadRefusal: (URL) -> String?
    let memoryStore: LocalMemoryStore
    @ObservationIgnored
    var pendingModelLoad: ModelLoadRequest?
    @ObservationIgnored
    var activeModelRequest: ModelLoadRequest?
    @ObservationIgnored
    var cachedContextLimit: (directoryURL: URL, tokens: Int?)?
    @ObservationIgnored
    var unloadedModelRequest: ModelLoadRequest?
    var autoUnloadIntervalSeconds = 1_800
    @ObservationIgnored
    var autoUnloadTask: Task<Void, Never>?
    @ObservationIgnored
    var lastModelActivity = Date.now
    @ObservationIgnored
    var needsEngineHistorySync = false
    @ObservationIgnored
    var conversationSwitchGeneration: UInt64 = 0
    @ObservationIgnored
    var openConversationTask: Task<Void, Never>?
    /// Stops the benchmark step in flight, if any.
    @ObservationIgnored
    var cancelBenchmark: (() -> Void)?
    var conversationID = UUID()
    var conversationCreatedAt = Date.now
    var generationSaveTask: Task<Void, Never>?
    var stopRequested = false {
        didSet {
            guard stopRequested else { return }
            queryRewriteTask?.cancel()
            webSearchTask?.cancel()
            summaryTask?.cancel()
        }
    }
    var generationCompletionWaiters: [CheckedContinuation<Void, Never>] = []

    // Streaming coalescing state (~33ms batching via ChatStreamCoalescer)
    @ObservationIgnored
    var pendingIsThinking = false
    @ObservationIgnored
    var streamFirstChunkAt: Date?
    @ObservationIgnored
    var lastThroughputSampleDate: Date = .distantPast
    @ObservationIgnored
    var approximateTokenEvents = 0

    @ObservationIgnored
    private let widgetPublisher = WidgetSnapshotPublisher()

    @ObservationIgnored
    let generationActivity = GenerationActivity()

    var isServingExternalRequest: Bool {
        activeExternalRequestCount > 0
    }

    init(
        engine: any ChatEngine = LocalChatEngine(),
        conversationStore: LocalConversationStore = LocalConversationStore(),
        dependencies: AppDependencies = .live
    ) {
        let initialID = UUID()
        self.engine = engine
        self.conversationStore = conversationStore
        self.skillStore = dependencies.skillStore
        self.documentStore = dependencies.documentStore
        self.benchmarkHistoryStore = dependencies.benchmarkHistoryStore
        self.mcpClient = dependencies.mcpClient
        self.webSearch = dependencies.webSearch
        self.automaticWebSearch = dependencies.automaticWebSearch
        self.agentProfile = dependencies.agentProfile
        self.loadRefusal = dependencies.loadRefusal
        self.memoryStore = dependencies.memoryStore
        self.conversationID = initialID
        self.activeConversationID = initialID
    }

    convenience init(previewModel: LocalModel, messages: [ChatMessage], tokensPerSecond: Double = 78.4) {
        let previewStoreURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalMLXPreview-\(UUID().uuidString)", isDirectory: true)
        self.init(
            conversationStore: LocalConversationStore(rootURL: previewStoreURL),
            dependencies: .isolated(in: previewStoreURL)
        )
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
        self.init(
            conversationStore: LocalConversationStore(rootURL: previewStoreURL),
            dependencies: .isolated(in: previewStoreURL)
        )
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

    func publishWidgetSnapshot(statusOverride: String? = nil) {
        let status: String
        if let statusOverride {
            status = statusOverride
        } else if isGenerating {
            status = isThinking ? localizedString("Thinking") : localizedString("Generating")
        } else if loadedModelID != nil {
            status = localizedString("On Device")
        } else {
            status = localizedString("Model Unloaded")
        }

        let chats = LocalMLXWidgetChatLists(
            conversations: recentConversations.filter { !$0.archived },
            createdProjects: LocalMLXWidgetChatLists.createdProjects()
        )
        let snapshot = LocalMLXWidgetSnapshot(
            activeModelName: loadedModelName,
            modelStatus: status,
            isGenerating: isGenerating,
            lastTokensPerSecond: liveTokensPerSecond,
            loadedModelMemoryBytes: loadedModelMemoryBytes,
            recentConversations: chats.recent,
            pinnedConversations: chats.pinned,
            projects: chats.projects,
            isLocked: UserDefaults.standard.bool(forKey: LocalMLXPreferenceKeys.appLockEnabled),
            memory: LocalMLXWidgetMemory(memoryReading),
            updatedAt: .now
        )
        let publisher = widgetPublisher
        Task {
            await publisher.enqueue(snapshot)
        }
    }
}
