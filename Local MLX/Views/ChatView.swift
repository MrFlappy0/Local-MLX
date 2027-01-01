import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct ChatWorkspaceHandoff: Identifiable {
    let id: UUID
    let attachments: [DocumentAttachment]
    let query: String
    /// The question was asked from the Documents screen, so it goes out without another tap.
    let sends: Bool

    init(id: UUID = UUID(), attachments: [DocumentAttachment], query: String, sends: Bool = false) {
        self.id = id
        self.attachments = attachments
        self.query = query
        self.sends = sends
    }
}


struct ChatView: View {
    let library: LocalModelLibrary
    let viewModel: LocalChatViewModel
    let generationSettings: GenerationSettingsStore
    let onOpenDiscover: (() -> Void)?
    let onOpenModels: () -> Void
    let onOpenSkills: (() -> Void)?
    let onOpenRuntimeSettings: () -> Void
    var modelCenter: ModelCenterViewModel? = nil
    let onVoiceInput: ((Binding<String>) -> Void)?
    let isVoiceInputActive: Bool
    let onVoiceConversation: (() -> Void)?
    let externalFocusTrigger: Int
    @Binding private var workspaceHandoff: ChatWorkspaceHandoff?
    @Binding private var pendingPromptDraft: String?
    @Binding var isInspectorPresented: Bool

    init(
        library: LocalModelLibrary,
        viewModel: LocalChatViewModel,
        generationSettings: GenerationSettingsStore,
        composer: ComposerModel? = nil,
        onVoiceInput: ((Binding<String>) -> Void)? = nil,
        isVoiceInputActive: Bool = false,
        onVoiceConversation: (() -> Void)? = nil,
        workspaceHandoff: Binding<ChatWorkspaceHandoff?> = .constant(nil),
        pendingPromptDraft: Binding<String?> = .constant(nil),
        isInspectorPresented: Binding<Bool> = .constant(false),
        externalFocusTrigger: Int = 0,
        onOpenDiscover: (() -> Void)? = nil,
        onOpenModels: @escaping () -> Void,
        onOpenSkills: (() -> Void)? = nil,
        onOpenRuntimeSettings: @escaping () -> Void = {},
        modelCenter: ModelCenterViewModel? = nil
    ) {
        self.library = library
        self.viewModel = viewModel
        self.generationSettings = generationSettings
        self.sharedComposer = composer
        self.onVoiceInput = onVoiceInput
        self.isVoiceInputActive = isVoiceInputActive
        self.onVoiceConversation = onVoiceConversation
        self.externalFocusTrigger = externalFocusTrigger
        self._workspaceHandoff = workspaceHandoff
        self._pendingPromptDraft = pendingPromptDraft
        self._isInspectorPresented = isInspectorPresented
        self.onOpenDiscover = onOpenDiscover
        self.onOpenModels = onOpenModels
        self.onOpenSkills = onOpenSkills
        self.onOpenRuntimeSettings = onOpenRuntimeSettings
        self.modelCenter = modelCenter
    }

    @Environment(\.locale) var locale

    /// The placeholder title is stored in the system language; show it in the chosen one.
    private var displayedConversationTitle: String {
        viewModel.currentConversationTitle == LocalConversation.untitledTitle
            ? localizedString("New Conversation", locale: locale)
            : viewModel.currentConversationTitle
    }
    @Environment(\.horizontalSizeClass) var horizontalSizeClass

    /// Previews have no coordinator to own the draft.
    @State private var localComposer = ComposerModel()
    private let sharedComposer: ComposerModel?
    var composer: ComposerModel { sharedComposer ?? localComposer }

    var draftMessage: String {
        get { composer.text }
        nonmutating set { composer.text = newValue }
    }
    var selectedAttachments: [DocumentAttachment] {
        get { composer.attachments }
        nonmutating set { composer.attachments = newValue }
    }
    var isExtractingAttachments: Bool {
        get { composer.isExtractingAttachments }
        nonmutating set { composer.isExtractingAttachments = newValue }
    }
    var imageImportTask: Task<Void, Never>? {
        get { composer.imageImportTask }
        nonmutating set { composer.imageImportTask = newValue }
    }
    var imageImportID: UUID? {
        get { composer.imageImportID }
        nonmutating set { composer.imageImportID = newValue }
    }
    @State var imageSupportNotice: String?
    @State var isInstructionsPresented = false
    @State private var isWorkspacePresented = false
    @State var isSlashHelpPresented = false
    @State var draftSystemInstruction = ""
    var editingMessageID: UUID? {
        get { composer.editingMessageID }
        nonmutating set { composer.editingMessageID = newValue }
    }
    var draftBeforeEditing: (text: String, attachments: [DocumentAttachment])? {
        get { composer.textBeforeEditing }
        nonmutating set { composer.textBeforeEditing = newValue }
    }
    @State var isStoppingGeneration = false
    /// Set when a send was attempted before any model was chosen.
    @State var isModelChoiceHighlighted = false
    @State var composerFocusTrigger = 0
    @State var feedbackBanner: ChatFeedbackBannerState?
    @State var feedbackDismissTask: Task<Void, Never>?
    @State var exportDocument: ConversationExportDocument?
    @State var savedPrompts: [CustomSystemPrompt] = []
    @State var exportFilename = "Conversation.md"
    @State var isExportSheetPresented = false
    @State var find = ChatFindModel()

    var body: some View {
        VStack(spacing: 0) {
            if library.isLoading && !viewModel.hasOpenConversation {
                ProgressView("Loading Models")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // The composer floats over the transcript: messages scroll beneath it and
                // SwiftUI keeps it above the keyboard on iOS without a manual offset.
                ChatScreen(centersComposer: !viewModel.hasMessages && !isCompactWidth && !needsModelChoice) {
                    // Apart, so a streamed fragment redraws the transcript and a keystroke the composer.
                    DeferredView { conversationWorkspaceContent(selectedModel: library.selectedModel) }
                } composer: {
                    DeferredView { composerPanel(for: library.selectedModel) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LocalMLXTheme.canvasBackground)
        .tracksPointer()
        .navigationTitle(displayedConversationTitle)
        .toolbar {
            ChatToolbarContent(
                isResettingConversation: viewModel.isResettingConversation,
                isStoppingGeneration: isStoppingGeneration,
                isGenerating: viewModel.isGenerating,
                isServingExternalRequest: viewModel.isServingExternalRequest,
                canStartNewConversation: ChatToolbarRules.canStartNewConversation(
                    messageCount: viewModel.hasMessages ? 1 : 0,
                    isBusy: viewModel.isBusy
                ),
                onShowWorkspaces: { isWorkspacePresented = true },
                onStop: { stopGenerationAction() },
                onNewConversation: {
                    Task {
                        await viewModel.newConversation()
                        draftMessage = ""
                    }
                },
                onToggleInspector: { isInspectorPresented.toggle() },
                isCompact: isCompactWidth,
                modelCenter: modelCenter,
                library: library,
                isPrivateChat: viewModel.isPrivateChat,
                canTogglePrivateChat: !viewModel.isBusy,
                onTogglePrivateChat: {
                    Task {
                        if viewModel.isPrivateChat {
                            await viewModel.endPrivateChat()
                        } else {
                            await viewModel.startPrivateChat()
                        }
                        draftMessage = ""
                        composerFocusTrigger += 1
                    }
                },
                onFind: viewModel.hasMessages ? { find.present() } : nil
            )
        }
        // Lets the menu bar's Find command reach the chat on screen.
        .focusedSceneValue(viewModel.hasMessages ? find : nil)
        #if os(iOS)
        .sheet(isPresented: Binding(
            get: { horizontalSizeClass == .compact && isInspectorPresented },
            set: { if horizontalSizeClass == .compact { isInspectorPresented = $0 } }
        )) {
            NavigationStack {
                inspectorContent
                    .localizedNavigationTitle("Inspector")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { isInspectorPresented = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
        .inspector(isPresented: Binding(
            get: { horizontalSizeClass != .compact && isInspectorPresented },
            set: { if horizontalSizeClass != .compact { isInspectorPresented = $0 } }
        )) {
            inspectorContent
                .inspectorColumnWidth(min: 270, ideal: 300, max: 350)
        }
        #else
        .inspector(isPresented: $isInspectorPresented) {
            inspectorContent
                .inspectorColumnWidth(min: 270, ideal: 300, max: 350)
        }
        #endif
        .task(id: library.selectedModelID) {
            isModelChoiceHighlighted = false
            // The built-in Apple model has no weights to load, so choosing it is enough.
            guard let model = library.selectedModel,
                  model.isAppleSystemModel, viewModel.loadedModelID != model.id
            else { return }
            await loadModel(model)
        }
        .task(id: workspaceHandoff?.id) {
            guard let workspaceHandoff else { return }
            // A draft or files already waiting are shown first, never sent unseen.
            let isComposerEmpty = draftMessage.isEmpty && selectedAttachments.isEmpty
            applyWorkspaceSelection(
                attachments: workspaceHandoff.attachments,
                query: workspaceHandoff.query
            )
            self.workspaceHandoff = nil
            if workspaceHandoff.sends, isComposerEmpty {
                // Sent as written: a question starting with "/" is not a command.
                dispatchPrompt(workspaceHandoff.query, for: library.selectedModel, settings: generationSettings.settings)
            }
        }
        .onChange(of: pendingPromptDraft, initial: true) { _, draft in
            guard let draft, !draft.isEmpty else { return }
            draftMessage = ComposerModel.appending(draft, to: draftMessage)
            pendingPromptDraft = nil
            composerFocusTrigger += 1
        }
        .onChange(of: externalFocusTrigger) { _, _ in
            composerFocusTrigger += 1
        }
        // Also runs when the screen comes back, for a chat opened from another section.
        .onChange(of: viewModel.activeConversationID, initial: true) { _, conversationID in
            guard composer.conversationID != conversationID else { return }
            find.close()
            let isFirstAppearance = composer.conversationID == nil
            composer.conversationID = conversationID
            guard !isFirstAppearance else { return }
            editingMessageID = nil
            draftBeforeEditing = nil
            cancelImageImport()
        }
        .onChange(of: viewModel.isGenerating) { _, isGenerating in
            guard !isGenerating else { return }
            isStoppingGeneration = false
            // VoiceOver users hear the end of a reply without watching it.
            if viewModel.errorMessage == nil, viewModel.hasMessages {
                AccessibilityNotification.Announcement(localizedString("Response complete", locale: locale)).post()
            }
        }
        .onChange(of: viewModel.errorMessage) { _, message in
            if let message { AccessibilityNotification.Announcement(message).post() }
        }
        .onChange(of: viewModel.newlyRemembered) { _, entry in
            guard let entry else { return }
            viewModel.newlyRemembered = nil
            showFeedback(
                icon: "brain",
                message: localizedString("Saved to memory: \(entry.text)", locale: locale),
                undoMemoryID: entry.id
            )
        }
        .onAppear {
            viewModel.recordModelActivity()
        }
        .onChange(of: draftMessage) { _, _ in
            viewModel.recordModelActivity()
        }
        .alert(
            "This Model Can't See Images",
            isPresented: Binding(
                get: { imageSupportNotice != nil },
                set: { if !$0 { imageSupportNotice = nil } }
            )
        ) {
            Button("Choose a Model…", action: onOpenModels)
            Button("OK", role: .cancel) {}
        } message: {
            Text(imageSupportNotice ?? "")
        }
        .sheet(isPresented: $isInstructionsPresented) {
            NavigationStack {
                ConversationInstructionsSheet(
                    instruction: $draftSystemInstruction,
                    onSave: {
                        Task {
                            await viewModel.updateSystemInstruction(draftSystemInstruction)
                            if viewModel.currentSystemInstruction == draftSystemInstruction.trimmingCharacters(in: .whitespacesAndNewlines) {
                                isInstructionsPresented = false
                            }
                        }
                    },
                    onCancel: { isInstructionsPresented = false }
                )
            }
            .presentationDetents([.large])
        }
        .sheet(isPresented: $isSlashHelpPresented) {
            SlashCommandHelpSheet { insertion in
                isSlashHelpPresented = false
                draftMessage = insertion
                composerFocusTrigger += 1
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $isWorkspacePresented) {
            DocumentWorkspaceView(isPresentedAsSheet: true) { attachments, query in
                applyWorkspaceSelection(attachments: attachments, query: query)
                isWorkspacePresented = false
            }
            #if os(macOS)
            .frame(minWidth: 720, minHeight: 520)
            #endif
        }
        // Also after the inspector, where prompts are saved and deleted.
        .task(id: isInspectorPresented) {
            savedPrompts = (try? await CustomPromptLibraryStore.shared.prompts()) ?? []
        }
        .fileExporter(
            isPresented: $isExportSheetPresented,
            document: exportDocument,
            contentType: exportDocument?.contentType ?? .markdown,
            defaultFilename: exportFilename
        ) { result in
            switch result {
            case .success:
                showFeedback(
                    icon: "checkmark.circle",
                    message: localizedString("Conversation exported.", locale: locale)
                )
            case .failure(let error):
                viewModel.reportError(error.localizedDescription)
            }
            exportDocument = nil
        }
    }

    var isCompactWidth: Bool {
        #if os(iOS)
        horizontalSizeClass == .compact
        #else
        false
        #endif
    }

    private func openModelsFromInspector() {
        #if os(iOS)
        if horizontalSizeClass == .compact {
            // The inspector is a sheet here: the next one cannot open until it has closed.
            isInspectorPresented = false
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                onOpenModels()
            }
            return
        }
        #endif
        onOpenModels()
    }

    var inspectorContent: some View {
        ChatInspectorView(
            selectedModel: library.selectedModel,
            availableModels: library.models,
            viewModel: viewModel,
            generationSettings: generationSettings,
            onOpenModels: openModelsFromInspector,
            onReloadDraftModel: {
                guard let active = library.selectedModel else { return }
                Task {
                    _ = await viewModel.unloadModel()
                    await loadModel(active)
                }
            }
        )
    }
}

#Preview("Unloaded Conversation") {
    let demoConversation = LocalConversation(
        title: "MLX Memory Architecture",
        modelID: UUID(),
        modelName: "mlx-community/Qwen3-8B-4bit",
        messages: [
            ChatMessage(
                id: UUID(),
                role: .user,
                content: "How does unified memory benefit quantized inference on Apple Silicon?"
            ),
            ChatMessage(
                id: UUID(),
                role: .assistant,
                content: "Unified memory lets the CPU and GPU share the exact same physical DRAM pool without PCIe copies, so 4-bit weights stay resident once and stream directly into Metal compute kernels.",
                modelName: "mlx-community/Qwen3-8B-4bit"
            ),
        ]
    )
    let library = LocalModelLibrary(previewModels: [])
    let viewModel = LocalChatViewModel(previewConversation: demoConversation)
    NavigationStack {
        ChatView(
            library: library,
            viewModel: viewModel,
            generationSettings: GenerationSettingsStore(),
            onOpenModels: {}
        )
    }
    #if os(macOS)
    .frame(width: 920, height: 640)
    #endif
}

#Preview("Main Chat") {
    let demoModel = LocalModel(
        id: UUID(),
        name: "mlx-community/Qwen3-0.6B-4bit",
        directoryName: "preview-qwen3",
        importedAt: .now,
        kind: .text
    )
    let demoMessages = [
        ChatMessage(
            id: UUID(),
            role: .user,
            content: "Summarize the actor isolation rules for LocalChatEngine in Swift 6."
        ),
        ChatMessage(
            id: UUID(),
            role: .assistant,
            content: """
            `LocalChatEngine` is an actor that exclusively owns the MLX `ModelContainer` and `ChatSession`.

            - **Serialized lifecycle**: Loading, generation, resetting, and unloading run sequentially inside the actor.
            - **Cancellation safety**: Pending generation tasks are awaited before replacing or releasing session state.
            """,
            generationMetrics: GenerationMetrics(
                timeToFirstToken: 0.12,
                generatedTokenCount: 54,
                generationDuration: 0.68,
                tokenCountSource: .model,
                promptTokenCount: 42,
                cachedPromptTokenCount: 16,
                promptDuration: 0.05,
                peakMemoryBytes: 620_000_000
            ),
            modelName: demoModel.name
        ),
    ]
    let library = LocalModelLibrary(previewModels: [demoModel])
    let viewModel = LocalChatViewModel(previewModel: demoModel, messages: demoMessages, tokensPerSecond: 79.4)
    NavigationStack {
        ChatView(
            library: library,
            viewModel: viewModel,
            generationSettings: GenerationSettingsStore(),
            onOpenModels: {}
        )
    }
    #if os(macOS)
    .frame(width: 920, height: 640)
    #endif
}

#Preview("Empty Chat") {
    NavigationStack {
        ChatView(
            library: LocalModelLibrary(previewModels: []),
            viewModel: LocalChatViewModel(
                conversationStore: LocalConversationStore(
                    rootURL: FileManager.default.temporaryDirectory.appendingPathComponent("LocalMLXPreview-empty", isDirectory: true)
                )
            ),
            generationSettings: GenerationSettingsStore(),
            onOpenModels: {}
        )
    }
    #if os(macOS)
    .frame(width: 920, height: 640)
    #endif
}
