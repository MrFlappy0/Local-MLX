import Foundation
import Testing
@testable import Local_MLX

@Suite("Conversation and model lifecycle decoupling")
@MainActor
struct ConversationDecouplingTests {
    private func makeTempStore() throws -> (LocalConversationStore, URL) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalMLX-ConvDecouple-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return (LocalConversationStore(rootURL: root), root)
    }

    private func makeSampleConversation(
        id: UUID = UUID(),
        title: String = "Architecture Review",
        modelID: UUID? = UUID(),
        modelName: String? = "mlx-community/Qwen3-8B-4bit",
        systemInstruction: String? = "Be concise and cite files.",
        withAttachment: Bool = true
    ) -> LocalConversation {
        let segment = withAttachment
            ? DocumentTextSegment(
                text: "Unified memory avoids PCIe copies.",
                source: DocumentSourceReference(
                    fileName: "notes.md",
                    pageNumber: nil,
                    lineStart: 1,
                    lineEnd: 2,
                    imageRegion: nil
                )
            )
            : nil
        let attachment = segment.map {
            DocumentAttachment(
                id: UUID(),
                fileName: "notes.md",
                format: .markdown,
                segments: [$0],
                isTruncated: false
            )
        }

        let userMessage = ChatMessage(
            id: UUID(),
            role: .user,
            content: "Explain unified memory.",
            attachments: attachment.map { [$0] },
            sourceSegments: segment.map { [$0] }
        )
        let assistantMessage = ChatMessage(
            id: UUID(),
            role: .assistant,
            content: "Apple Silicon shares DRAM across CPU and GPU.",
            generationMetrics: GenerationMetrics(
                timeToFirstToken: 0.14,
                generatedTokenCount: 120,
                generationDuration: 2.0,
                tokenCountSource: .model,
                promptTokenCount: 30,
                cachedPromptTokenCount: 0,
                promptDuration: 0.05,
                peakMemoryBytes: 512_000_000
            ),
            modelName: modelName,
            versions: [
                ChatMessageVersion(content: "Initial draft."),
                ChatMessageVersion(content: "Apple Silicon shares DRAM across CPU and GPU.")
            ],
            activeVersionIndex: 1
        )
        return LocalConversation(
            id: id,
            title: title,
            modelID: modelID,
            modelName: modelName,
            systemInstruction: systemInstruction,
            messages: [userMessage, assistantMessage]
        )
    }

    @Test("tracks reasoning only while generating and clears it when generation ends")
    func chatOperationStateThinkingSubstate() {
        var state = ChatOperationState.idle

        state.setThinking(true)
        #expect(!state.isThinking)
        #expect(state == .idle)

        let beganGeneration = state.begin(.generation)
        #expect(beganGeneration)
        #expect(!state.isThinking)

        state.setThinking(true)
        #expect(state.isThinking)
        #expect(state.isGenerating)
        state.setThinking(false)
        #expect(!state.isThinking)

        state.setThinking(true)
        state.finish(.generation)
        #expect(state == .idle)
        #expect(!state.isThinking)

        // A late stream batch after generation ended must not resurrect the flag.
        state.setThinking(true)
        #expect(state == .idle)
        #expect(!state.isThinking)
    }

    @Test("serializes exclusive operations and completes reset after stopped generation")
    func chatOperationStateTransitions() {
        var state = ChatOperationState.idle

        let beganModelLoad = state.begin(.modelLoad)
        #expect(beganModelLoad)
        #expect(state.isLoadingModel)
        let resetDuringLoad = state.beginReset(stoppingGeneration: false)
        #expect(!resetDuringLoad)
        state.finish(.modelLoad)
        #expect(state == .idle)

        let beganGeneration = state.begin(.generation)
        #expect(beganGeneration)
        #expect(state.isGenerating)
        #expect(state.isBusy)
        let beganModelLoadDuringGeneration = state.begin(.modelLoad)
        #expect(!beganModelLoadDuringGeneration)

        let beganReset = state.beginReset(stoppingGeneration: true)
        #expect(beganReset)
        #expect(state.isGenerating)
        #expect(state.isResettingConversation)
        state.finish(.generation)

        #expect(!state.isGenerating)
        #expect(state.isResettingConversation)
        state.finishReset()
        #expect(state == .idle)

        let beganUnload = state.begin(.modelUnload)
        #expect(beganUnload)
        #expect(state.isUnloadingModel)
        let generationDuringUnload = state.begin(.generation)
        #expect(!generationDuringUnload)
        state.finish(.modelUnload)
        #expect(state == .idle)

        let beganIdleReset = state.beginReset(stoppingGeneration: false)
        #expect(beganIdleReset)
        #expect(state.isResettingConversation)
        #expect(!state.isGenerating)
        state.finishReset()
        #expect(state == .idle)

        let beganBenchmark = state.begin(.benchmark)
        #expect(beganBenchmark)
        state.finish(.generation)
        #expect(state.isBenchmarking)
        state.finish(.benchmark)
        #expect(!state.isBusy)
    }

    @Test("opens an existing conversation without any loaded model")
    func opensConversationWithoutLoadedModel() async throws {
        let (store, root) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: root) }

        let conversation = makeSampleConversation()
        _ = try await store.save(conversation)

        let viewModel = LocalChatViewModel(conversationStore: store, dependencies: .scratch)
        await viewModel.openConversation(conversation)

        #expect(viewModel.loadedModelID == nil)
        #expect(!viewModel.isLoadingModel)
        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.modelLoadError == nil)
        #expect(viewModel.activeConversationID == conversation.id)
        #expect(viewModel.currentConversationTitle == "Architecture Review")
        #expect(viewModel.conversationModelID == conversation.modelID)
        #expect(viewModel.conversationModelName == "mlx-community/Qwen3-8B-4bit")
        #expect(viewModel.currentSystemInstruction == "Be concise and cite files.")
        #expect(viewModel.messages.count == 2)
        #expect(viewModel.messages[0].attachments?.first?.fileName == "notes.md")
        #expect(viewModel.messages[0].sourceSegments?.first?.source.lineStart == 1)
        #expect(viewModel.messages[0].sourceSegments?.first?.source.lineEnd == 2)
        #expect(viewModel.messages[1].modelName == "mlx-community/Qwen3-8B-4bit")
    }

    @Test("branching a reply creates a new chat and leaves the original alone")
    func branchingKeepsTheOriginal() async throws {
        let (store, root) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: root) }

        let conversation = makeSampleConversation()
        _ = try await store.save(conversation)
        let viewModel = LocalChatViewModel(conversationStore: store, dependencies: .scratch)
        await viewModel.openConversation(conversation)

        await viewModel.branchConversation(through: conversation.messages[1].id)

        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.activeConversationID != conversation.id)
        #expect(viewModel.messages.map(\.id) == conversation.messages.prefix(2).map(\.id))
        let original = try await store.readConversation(id: conversation.id)
        #expect(original?.title == "Architecture Review")
        #expect(original?.messages.count == 2)
    }

    @Test("opens a conversation cleanly after unloading a model")
    func opensConversationAfterUnload() async throws {
        let (store, root) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: root) }

        let conversation = makeSampleConversation()
        _ = try await store.save(conversation)

        let viewModel = LocalChatViewModel(conversationStore: store, dependencies: .scratch)
        let unloaded = await viewModel.unloadModel()
        #expect(unloaded)

        await viewModel.openConversation(conversation)
        #expect(viewModel.loadedModelID == nil)
        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.messages.count == 2)
    }

    @Test("opens a conversation when its original model was deleted or is absent")
    func opensConversationWhenOriginalModelMissing() async throws {
        let (store, root) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: root) }

        let deletedModelID = UUID()
        let conversation = makeSampleConversation(
            modelID: deletedModelID,
            modelName: "mlx-community/Deleted-Model-4bit"
        )
        _ = try await store.save(conversation)

        let otherInstalledModel = LocalModel(
            id: UUID(),
            name: "mlx-community/Qwen3-0.6B-4bit",
            directoryName: "qwen3-0.6b",
            importedAt: .now,
            kind: .text
        )
        let library = LocalModelLibrary(previewModels: [otherInstalledModel])
        let viewModel = LocalChatViewModel(conversationStore: store, dependencies: .scratch)
        let coordinator = AppCoordinator(
            modelLibrary: library,
            conversationStore: store,
            chatViewModel: viewModel,
            dependencies: .scratch
        )

        coordinator.openConversation(conversation)
        try await Task.sleep(for: .milliseconds(50))

        #expect(coordinator.selectedSection == .chat)
        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.modelLoadError == nil)
        #expect(viewModel.activeConversationID == conversation.id)
        #expect(viewModel.messages.count == 2)
        #expect(viewModel.conversationModelID == deletedModelID)
        #expect(viewModel.conversationModelName == "mlx-community/Deleted-Model-4bit")
        #expect(!viewModel.isLoadingModel)
    }

    @Test("opens an iCloud-synced conversation on a device with zero installed models")
    func opensSyncedConversationWithNoInstalledModels() async throws {
        let (store, root) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: root) }

        let syncedConversation = makeSampleConversation(
            title: "Synced from iPhone",
            modelID: UUID(),
            modelName: "mlx-community/Qwen3-4B-4bit"
        )
        _ = try await store.save(syncedConversation, preserveTimestamp: true)

        let emptyLibrary = LocalModelLibrary(previewModels: [])
        let viewModel = LocalChatViewModel(conversationStore: store, dependencies: .scratch)
        let coordinator = AppCoordinator(
            modelLibrary: emptyLibrary,
            conversationStore: store,
            chatViewModel: viewModel,
            dependencies: .scratch
        )

        coordinator.openConversation(syncedConversation)
        try await Task.sleep(for: .milliseconds(50))

        #expect(coordinator.selectedSection == .chat)
        #expect(viewModel.hasOpenConversation)
        #expect(viewModel.messages.count == 2)
        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.conversationModelName == "mlx-community/Qwen3-4B-4bit")
    }

    @Test("switching conversations does not trigger model loading or rewrite historical metadata")
    func switchingConversationsDoesNotLoadModelsOrRewriteMetadata() async throws {
        let (store, root) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: root) }

        let modelA = LocalModel(
            id: UUID(),
            name: "mlx-community/Qwen3-0.6B-4bit",
            directoryName: "model-a",
            importedAt: .now,
            kind: .text
        )
        let modelB = LocalModel(
            id: UUID(),
            name: "mlx-community/Qwen3-8B-4bit",
            directoryName: "model-b",
            importedAt: .now,
            kind: .text
        )
        let convA = makeSampleConversation(title: "Conv A", modelID: modelA.id, modelName: modelA.name)
        let convB = makeSampleConversation(title: "Conv B", modelID: modelB.id, modelName: modelB.name)
        _ = try await store.save(convA)
        _ = try await store.save(convB)

        let library = LocalModelLibrary(previewModels: [modelA, modelB], selectedModelID: modelA.id)
        let viewModel = LocalChatViewModel(conversationStore: store, dependencies: .scratch)
        let coordinator = AppCoordinator(
            modelLibrary: library,
            conversationStore: store,
            chatViewModel: viewModel,
            dependencies: .scratch
        )

        coordinator.openConversation(convA)
        await viewModel.openConversationTask?.value
        #expect(viewModel.activeConversationID == convA.id)
        #expect(library.selectedModelID == modelA.id)
        #expect(!viewModel.isLoadingModel)
        #expect(viewModel.loadedModelID == nil)

        coordinator.openConversation(convB)
        await viewModel.openConversationTask?.value
        #expect(viewModel.activeConversationID == convB.id)
        #expect(library.selectedModelID == modelB.id)
        #expect(!viewModel.isLoadingModel)
        #expect(viewModel.loadedModelID == nil)
        #expect(viewModel.conversationModelID == modelB.id)
        #expect(viewModel.conversationModelName == modelB.name)

        // Persisted historical metadata for convA remains untouched.
        let reloadedA = try await store.readConversation(id: convA.id)
        #expect(reloadedA?.modelID == modelA.id)
        #expect(reloadedA?.modelName == modelA.name)
    }

    @Test("failed model loading preserves open transcript and metadata")
    func failedModelLoadPreservesTranscript() async throws {
        let (store, root) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: root) }

        let modelID = UUID()
        let conversation = makeSampleConversation(
            title: "Important Thread",
            modelID: modelID,
            modelName: "mlx-community/Qwen3-8B-4bit"
        )
        _ = try await store.save(conversation)

        let viewModel = LocalChatViewModel(conversationStore: store, dependencies: .scratch)
        await viewModel.openConversation(conversation)

        let missingDirectory = root.appendingPathComponent("does-not-exist", isDirectory: true)
        await viewModel.load(
            modelID: modelID,
            name: "mlx-community/Qwen3-8B-4bit",
            directoryURL: missingDirectory,
            kind: .text
        )

        #expect(viewModel.loadedModelID == nil)
        #expect(viewModel.operationState == .idle)
        #expect(viewModel.modelLoadError != nil)
        #expect(viewModel.activeConversationID == conversation.id)
        #expect(viewModel.currentConversationTitle == "Important Thread")
        #expect(viewModel.conversationModelID == modelID)
        #expect(viewModel.conversationModelName == "mlx-community/Qwen3-8B-4bit")
        #expect(viewModel.messages.count == 2)
        #expect(viewModel.messages[0].content == "Explain unified memory.")
        #expect(viewModel.messages[1].content == "Apple Silicon shares DRAM across CPU and GPU.")
    }

    @Test("rapid conversation switching settles on the latest selection without stale state")
    func rapidConversationSwitchingAppliesLatestOnly() async throws {
        let (store, root) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: root) }

        let conv1 = makeSampleConversation(title: "First", modelName: "Model-1")
        let conv2 = makeSampleConversation(title: "Second", modelName: "Model-2")
        let conv3 = makeSampleConversation(title: "Third", modelName: "Model-3")
        _ = try await store.save(conv1)
        _ = try await store.save(conv2)
        _ = try await store.save(conv3)

        let viewModel = LocalChatViewModel(conversationStore: store, dependencies: .scratch)
        viewModel.queueRestore(conv1)
        viewModel.queueRestore(conv2)
        viewModel.queueRestore(conv3)

        // Waiting for the last switch itself: a fixed delay fails when the whole suite runs.
        await viewModel.openConversationTask?.value

        #expect(viewModel.activeConversationID == conv3.id)
        #expect(viewModel.currentConversationTitle == "Third")
        #expect(viewModel.conversationModelName == "Model-3")
        #expect(viewModel.errorMessage == nil)
    }

    @Test("unloaded conversation allows version switching, instruction updates, and starting a new chat")
    func unloadedConversationSupportsBranchAndInstructionUpdates() async throws {
        let (store, root) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: root) }

        let conversation = makeSampleConversation()
        _ = try await store.save(conversation)

        let viewModel = LocalChatViewModel(conversationStore: store, dependencies: .scratch)
        await viewModel.openConversation(conversation)

        let assistantID = conversation.messages[1].id
        await viewModel.selectMessageVersion(messageID: assistantID, index: 0)
        #expect(viewModel.messages[1].content == "Initial draft.")
        #expect(viewModel.messages[1].activeVersionIndex == 0)

        await viewModel.updateSystemInstruction("Updated offline instructions.")
        #expect(viewModel.currentSystemInstruction == "Updated offline instructions.")

        let persisted = try await store.readConversation(id: conversation.id)
        #expect(persisted?.messages[1].content == "Initial draft.")
        #expect(persisted?.systemInstruction == "Updated offline instructions.")
        #expect(persisted?.modelID == conversation.modelID)

        // Direct send without a loaded model reports actionable message without losing transcript.
        await viewModel.send("Hello")
        #expect(viewModel.errorMessage != nil)
        #expect(viewModel.messages.count == 2)

        await viewModel.newConversation()
        #expect(viewModel.messages.isEmpty)
        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.conversationModelID == nil)
    }

    @Test("invokes sync hooks on rename, pin, project assignment, conflict resolution, and delete")
    func invokesInjectedSyncHooksOnRenamePinProjectAndDelete() async throws {
        let (store, root) = try makeTempStore()
        defer { try? FileManager.default.removeItem(at: root) }

        let first = LocalConversation(
            title: "Original Title",
            syncConflictOriginalID: UUID(),
            messages: [ChatMessage(id: UUID(), role: .user, content: "First")]
        )
        let second = LocalConversation(
            title: "Second Thread",
            messages: [ChatMessage(id: UUID(), role: .user, content: "Second")]
        )
        _ = try await store.save(first)
        _ = try await store.save(second)

        let recorder = RecordedSyncEvents()
        let viewModel = LocalChatViewModel(conversationStore: store, dependencies: .scratch)
        viewModel.onConversationSaved = { conversation in
            await recorder.recordSave(conversation)
        }
        viewModel.onConversationDeleted = { id in
            try await recorder.recordDelete(id)
        }

        await viewModel.renameConversation(ConversationSummary(first), to: "Renamed Thread")
        let loadedAfterRename = try await store.readConversation(id: first.id)
        let afterRename = try #require(loadedAfterRename)
        await viewModel.togglePin(for: ConversationSummary(afterRename))
        let loadedAfterPin = try await store.readConversation(id: first.id)
        let afterPin = try #require(loadedAfterPin)
        await viewModel.setProjectName("MLX Notes", for: ConversationSummary(afterPin))
        let loadedAfterProject = try await store.readConversation(id: first.id)
        let afterProject = try #require(loadedAfterProject)
        await viewModel.resolveConflictCopy(ConversationSummary(afterProject))
        let loadedAfterResolve = try await store.readConversation(id: first.id)
        let afterResolve = try #require(loadedAfterResolve)

        let savedTitles = await recorder.savedTitles
        #expect(savedTitles == ["Renamed Thread", "Renamed Thread", "Renamed Thread", "Renamed Thread"])
        #expect(afterResolve.pinned)
        #expect(afterResolve.normalizedProjectName == "MLX Notes")
        #expect(afterResolve.syncConflictOriginalID == nil)

        await viewModel.deleteConversation(ConversationSummary(afterResolve))
        #expect(await recorder.deletedIDs == [first.id])
        #expect(try await store.readConversation(id: first.id) == nil)
        #expect(viewModel.errorMessage == nil)

        // When remote delete sync fails, local deletion persists and surfaces an actionable error.
        await recorder.setShouldFailDelete(true)
        await viewModel.deleteConversation(ConversationSummary(second))
        #expect(try await store.readConversation(id: second.id) == nil)
        #expect(viewModel.errorMessage != nil)
    }

    @Test("flags the engine for resynchronization and surfaces an error when history restore fails")
    func failedRollbackRestoreRequestsResynchronization() async throws {
        // A fresh engine has no loaded model, so restore throws. The view model must not swallow that.
        let viewModel = LocalChatViewModel(
            engine: LocalChatEngine(),
            conversationStore: LocalConversationStore(rootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("RestoreFailure-\(UUID().uuidString)", isDirectory: true)),
            dependencies: .scratch
        )
        #expect(viewModel.errorMessage == nil)

        await viewModel.restoreEngineHistoryAfterRollback([
            ChatMessage(id: UUID(), role: .user, content: "Question kept in the transcript")
        ])

        #expect(viewModel.needsEngineHistorySync)
        #expect(viewModel.errorMessage != nil)
    }
}

private actor RecordedSyncEvents {
    private(set) var savedTitles: [String] = []
    private(set) var deletedIDs: [UUID] = []
    private var shouldFailDelete = false

    func recordSave(_ conversation: LocalConversation) {
        savedTitles.append(conversation.title)
    }

    func setShouldFailDelete(_ fail: Bool) {
        shouldFailDelete = fail
    }

    func recordDelete(_ id: UUID) throws {
        if shouldFailDelete {
            throw iCloudSyncError.containerUnavailable
        }
        deletedIDs.append(id)
    }
}

@Suite("Spotlight")
struct SpotlightIndexerTests {
    @Test("indexes the title and never the messages")
    func indexesTitlesOnly() {
        let conversation = LocalConversation(
            title: "Bread",
            messages: [ChatMessage(id: UUID(), role: .user, content: "secret ingredient")]
        )

        let item = SpotlightIndexer.items(for: [ConversationSummary(conversation)])[0]

        #expect(item.uniqueIdentifier == conversation.id.uuidString)
        #expect(item.attributeSet.title == "Bread")
        #expect(item.attributeSet.contentDescription == nil)
        #expect(item.attributeSet.textContent == nil)
    }
}
