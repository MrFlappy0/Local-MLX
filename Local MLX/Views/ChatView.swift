import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct ChatWorkspaceHandoff: Identifiable {
    let id: UUID
    let attachments: [DocumentAttachment]
    let query: String

    init(id: UUID = UUID(), attachments: [DocumentAttachment], query: String) {
        self.id = id
        self.attachments = attachments
        self.query = query
    }
}


struct ChatView: View {
    let library: LocalModelLibrary
    let viewModel: LocalChatViewModel
    let generationSettings: GenerationSettingsStore
    let onOpenDiscover: (() -> Void)?
    let onOpenModels: () -> Void
    let onVoiceInput: ((Binding<String>) -> Void)?
    let isVoiceInputActive: Bool
    let externalFocusTrigger: Int
    @Binding private var workspaceHandoff: ChatWorkspaceHandoff?
    @Binding private var pendingPromptDraft: String?
    @Binding private var isInspectorPresented: Bool

    init(
        library: LocalModelLibrary,
        viewModel: LocalChatViewModel,
        generationSettings: GenerationSettingsStore,
        onVoiceInput: ((Binding<String>) -> Void)? = nil,
        isVoiceInputActive: Bool = false,
        workspaceHandoff: Binding<ChatWorkspaceHandoff?> = .constant(nil),
        pendingPromptDraft: Binding<String?> = .constant(nil),
        isInspectorPresented: Binding<Bool> = .constant(false),
        externalFocusTrigger: Int = 0,
        onOpenDiscover: (() -> Void)? = nil,
        onOpenModels: @escaping () -> Void
    ) {
        self.library = library
        self.viewModel = viewModel
        self.generationSettings = generationSettings
        self.onVoiceInput = onVoiceInput
        self.isVoiceInputActive = isVoiceInputActive
        self.externalFocusTrigger = externalFocusTrigger
        self._workspaceHandoff = workspaceHandoff
        self._pendingPromptDraft = pendingPromptDraft
        self._isInspectorPresented = isInspectorPresented
        self.onOpenDiscover = onOpenDiscover
        self.onOpenModels = onOpenModels
    }

    @Environment(\.locale) private var locale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var draftMessage = ""
    @State private var selectedAttachments: [DocumentAttachment] = []
    @State private var isExtractingAttachments = false
    @State private var isInstructionsPresented = false
    @State private var isWorkspacePresented = false
    @State private var isSlashHelpPresented = false
    @State private var draftSystemInstruction = ""
    @State private var editingMessageID: UUID?
    @State private var isErrorAlertPresented = false
    @State private var isStoppingGeneration = false
    @State private var composerFocusTrigger = 0
    @State private var feedbackBanner: ChatFeedbackBannerState?
    @State private var feedbackDismissTask: Task<Void, Never>?
    @State private var exportDocument: ConversationMarkdownExportDocument?
    @State private var exportFilename = "Conversation.md"
    @State private var isExportSheetPresented = false

    private var activeSlashSuggestions: [SlashCommandSuggestion] {
        SlashCommandParser.suggestions(
            for: draftMessage,
            models: library.models,
            activeModelID: library.selectedModelID
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            if library.selectedModel != nil {
                ChatHeaderView(
                    selectedModel: library.selectedModel,
                    models: library.models,
                    isDisabled: library.isLoading || viewModel.isBusy,
                    isModelLoaded: library.selectedModel.map { viewModel.loadedModelID == $0.id } ?? false,
                    isLoadingModel: viewModel.isLoadingModel,
                    isGenerating: viewModel.isGenerating,
                    isThinking: viewModel.isThinking,
                    isBenchmarking: viewModel.isBenchmarking,
                    isServingExternalRequest: viewModel.isServingExternalRequest,
                    isUnloadingModel: viewModel.isUnloadingModel,
                    isResettingConversation: viewModel.isResettingConversation,
                    liveTokensPerSecond: viewModel.liveTokensPerSecond,
                    loadedModelMemoryBytes: viewModel.loadedModelMemoryBytes,
                    isThinkingEnabled: generationSettings.settings.enableThinking,
                    onToggleThinking: {
                        let nextValue = !generationSettings.settings.enableThinking
                        generationSettings.setEnableThinking(nextValue)
                        showFeedback(
                            icon: nextValue ? "brain.head.profile" : "bolt.fill",
                            message: localizedString(
                                nextValue
                                    ? "Thinking mode enabled."
                                    : "Fast mode enabled (thinking off).",
                                locale: locale
                            )
                        )
                    },
                    onSelectModel: library.selectModel,
                    onLoadModel: {
                        guard let model = library.selectedModel else { return }
                        Task { await loadModel(model) }
                    },
                    onUnloadModel: {
                        Task { _ = await viewModel.unloadModel() }
                    },
                    onOpenModels: onOpenModels
                )
            }

            if let prefillProgress = viewModel.prefillProgress, viewModel.isGenerating {
                ProgressView(value: prefillProgress)
                    .progressViewStyle(.linear)
                    .tint(LocalMLXTheme.accent)
                    .accessibilityLabel("Prefilling prompt")
            }

            if library.isLoading {
                ProgressView("Loading Models")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let model = library.selectedModel {
                selectedModelContent(model)
            } else {
                ChatEmptyState(
                    onOpenDiscover: onOpenDiscover ?? onOpenModels,
                    onOpenModels: onOpenModels
                )
            }
        }
        .background(LocalMLXTheme.canvasBackground)
        .navigationTitle(viewModel.currentConversationTitle)
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    isWorkspacePresented = true
                } label: {
                    Label("Document Workspaces", systemImage: "folder")
                }
                .help("Search local document collections")
            }

            ToolbarItem(placement: .primaryAction) {
                if viewModel.isResettingConversation {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Starting a New Conversation")
                } else if isStoppingGeneration {
                    ProgressView("Stopping Generation")
                        .controlSize(.small)
                } else if viewModel.isGenerating {
                    Button {
                        stopGenerationAction()
                    } label: {
                        Label("Stop Generation", systemImage: "stop.fill")
                    }
                    .help("Stop the current response")
                } else if viewModel.isServingExternalRequest {
                    LocalMLXStatusPill(title: "Serving Local API", symbol: "network")
                } else {
                    Button {
                        Task {
                            await viewModel.newConversation()
                            draftMessage = ""
                        }
                    } label: {
                        Label("New Conversation", systemImage: "square.and.pencil")
                    }
                    .disabled(viewModel.messages.isEmpty || viewModel.isBusy)
                    .help("Start a new conversation")
                }
            }

            ToolbarItem(placement: .automatic) {
                Button {
                    isInspectorPresented.toggle()
                } label: {
                    Label("Inspector", systemImage: "sidebar.right")
                }
                .help("Show or hide model and sampling inspector")
            }
        }
        #if os(iOS)
        .sheet(isPresented: Binding(
            get: { horizontalSizeClass == .compact && isInspectorPresented },
            set: { if horizontalSizeClass == .compact { isInspectorPresented = $0 } }
        )) {
            NavigationStack {
                inspectorContent
                    .navigationTitle("Inspector")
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
            guard let model = library.selectedModel else { return }
            await loadModel(model)
            await viewModel.restorePendingConversationIfPossible()
        }
        .task(id: workspaceHandoff?.id) {
            guard let workspaceHandoff else { return }
            applyWorkspaceSelection(
                attachments: workspaceHandoff.attachments,
                query: workspaceHandoff.query
            )
            self.workspaceHandoff = nil
        }
        .onChange(of: pendingPromptDraft, initial: true) { _, draft in
            guard let draft, !draft.isEmpty else { return }
            draftMessage = draft
            pendingPromptDraft = nil
            composerFocusTrigger += 1
        }
        .onChange(of: externalFocusTrigger) { _, _ in
            composerFocusTrigger += 1
        }
        .onChange(of: viewModel.activeConversationID) { _, _ in
            editingMessageID = nil
        }
        .onChange(of: viewModel.pendingConversationRestoreID) { _, conversationID in
            guard conversationID != nil else { return }
            Task { await viewModel.restorePendingConversationIfPossible() }
        }
        .onChange(of: viewModel.errorMessage, initial: true) { _, message in
            isErrorAlertPresented = message != nil || library.errorMessage != nil
        }
        .onChange(of: library.errorMessage, initial: true) { _, message in
            isErrorAlertPresented = message != nil || viewModel.errorMessage != nil
        }
        .onChange(of: isErrorAlertPresented) { _, presented in
            if !presented {
                viewModel.clearError()
                library.clearError()
            }
        }
        .onAppear {
            viewModel.recordModelActivity()
        }
        .onChange(of: draftMessage) { _, _ in
            viewModel.recordModelActivity()
        }
        .alert("Chat Error", isPresented: $isErrorAlertPresented) {
            Button("OK", role: .cancel) {
                viewModel.clearError()
                library.clearError()
            }
        } message: {
            if let errorMessage = viewModel.errorMessage ?? library.errorMessage {
                Text(errorMessage)
            } else {
                Text("An unexpected error occurred.")
            }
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
            DocumentWorkspaceView { attachments, query in
                applyWorkspaceSelection(attachments: attachments, query: query)
                isWorkspacePresented = false
            }
            #if os(macOS)
            .frame(minWidth: 720, minHeight: 520)
            #endif
        }
        .fileExporter(
            isPresented: $isExportSheetPresented,
            document: exportDocument,
            contentType: .markdown,
            defaultFilename: exportFilename
        ) { result in
            switch result {
            case .success:
                showFeedback(
                    icon: "checkmark.circle",
                    message: localizedString("Conversation exported as Markdown.", locale: locale)
                )
            case .failure(let error):
                viewModel.reportError(error.localizedDescription)
            }
            exportDocument = nil
        }
    }

    @ViewBuilder
    private func selectedModelContent(_ model: LocalModel) -> some View {
        if viewModel.isLoadingModel && viewModel.messages.isEmpty {
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.large)
                Text("Loading Model")
                    .font(.headline)
                Text(model.name)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(24)
            .localMLXSurface(cornerRadius: LocalMLXTheme.cardCornerRadius)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage = viewModel.errorMessage ?? library.errorMessage,
                  viewModel.loadedModelID != model.id,
                  !viewModel.isLoadingModel,
                  viewModel.messages.isEmpty {
            VStack(spacing: 18) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(.orange)
                    .frame(width: 56, height: 56)
                    .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                VStack(spacing: 6) {
                    Text("Couldn't Load Model")
                        .font(.title3.weight(.semibold))
                    Text(errorMessage)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 10) {
                    Button("Retry") {
                        Task { await loadModel(model) }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(LocalMLXTheme.accent)

                    Button("Manage Models", action: onOpenModels)
                        .buttonStyle(.bordered)
                }
            }
            .padding(28)
            .frame(maxWidth: 480)
            .localMLXSurface(cornerRadius: LocalMLXTheme.cardCornerRadius)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                if viewModel.isLoadingModel {
                    HStack(spacing: 10) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Loading Model")
                            .font(.caption.weight(.semibold))
                        Text(model.name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .localMLXSurface(cornerRadius: 12)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }

                if viewModel.messages.isEmpty {
                    ChatReadyState(
                        modelName: model.name,
                        isModelLoaded: viewModel.loadedModelID == model.id,
                        onChoosePrompt: { prompt in
                            draftMessage = prompt
                            composerFocusTrigger += 1
                        },
                        onShowSlashHelp: {
                            isSlashHelpPresented = true
                        }
                    )
                } else {
                    ChatTranscriptView(
                        messages: viewModel.messages,
                        isGenerating: viewModel.isGenerating,
                        isThinking: viewModel.isThinking,
                        isBusy: viewModel.isBusy,
                        editingMessageID: editingMessageID,
                        activeModelName: viewModel.loadedModelName ?? model.name,
                        availableModels: library.models,
                        onEditMessage: beginEditing,
                        onRegenerateMessage: { assistantMessage in
                            Task {
                                if viewModel.loadedModelID != model.id {
                                    await loadModel(model)
                                }
                                guard viewModel.loadedModelID == model.id else { return }
                                await viewModel.regenerateResponse(
                                    forAssistantMessageID: assistantMessage.id,
                                    settings: generationSettings.settings
                                )
                            }
                        },
                        onRegenerateWithModel: { assistantMessage, targetModel in
                            Task {
                                if targetModel.id != library.selectedModelID {
                                    library.selectModel(targetModel)
                                }
                                if viewModel.loadedModelID != targetModel.id {
                                    await loadModel(targetModel)
                                }
                                guard viewModel.loadedModelID == targetModel.id else { return }
                                await viewModel.regenerateResponse(
                                    forAssistantMessageID: assistantMessage.id,
                                    settings: generationSettings.settings
                                )
                            }
                        },
                        onSelectMessageVersion: { messageID, versionIndex in
                            Task {
                                await viewModel.selectMessageVersion(messageID: messageID, index: versionIndex)
                            }
                        }
                    )
                }
            }

            composerPanel(for: model)
        }
    }

    private func composerPanel(for model: LocalModel) -> some View {
        VStack(spacing: 8) {
            if let approval = viewModel.pendingMCPApproval {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "wrench.and.screwdriver.fill")
                            .foregroundStyle(.orange)
                        Text("MCP Tool Approval Required")
                            .font(.caption.weight(.semibold))
                        Spacer()
                        Text(approval.server.name)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Text("\(approval.request.toolName) \(approval.request.rawArgumentsJSON)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .textSelection(.enabled)
                    HStack(spacing: 8) {
                        Button("Allow Once") {
                            Task { await viewModel.approvePendingMCPToolCall(settings: generationSettings.settings) }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LocalMLXTheme.accent)
                        .controlSize(.small)

                        Button("Decline", role: .cancel) {
                            viewModel.rejectPendingMCPToolCall()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                .padding(12)
                .frame(maxWidth: LocalMLXTheme.contentWidth, alignment: .leading)
                .localMLXSurface(cornerRadius: 14)
                .padding(.horizontal, 16)
            }

            if let feedbackBanner {
                ChatFeedbackBannerView(state: feedbackBanner) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        self.feedbackBanner = nil
                    }
                    feedbackDismissTask?.cancel()
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: LocalMLXTheme.contentWidth)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            VStack(alignment: .leading, spacing: 8) {
                if viewModel.contextTokenCount != nil || !viewModel.currentSystemInstruction.isEmpty || (!selectedAttachments.isEmpty && model.kind == .text) || isExtractingAttachments {
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) {
                            if let contextTokenCount = viewModel.contextTokenCount {
                                Label(
                                    "Last prompt: \(contextTokenCount.formatted()) tokens",
                                    systemImage: "text.alignleft"
                                )
                                .help("Prompt tokens reported by the model for the most recent reply. This is not the model's total context limit.")
                            }
                            if !viewModel.currentSystemInstruction.isEmpty {
                                Label("Custom Instructions", systemImage: "text.badge.star")
                            }
                            if let imageAttachment = selectedAttachments.first(where: { $0.format == .image && $0.imageData != nil }),
                               model.kind == .text {
                                Label {
                                    Text(
                                        imageAttachment.extractedText.isEmpty
                                            ? "No text was found in this image; choose a vision model to ask about it."
                                            : "Text models use extracted text from images."
                                    )
                                } icon: {
                                    Image(systemName: "text.viewfinder")
                                }
                            }
                            if isExtractingAttachments {
                                ProgressView("Reading Local Documents")
                                    .controlSize(.small)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                }

                ChatComposerView(
                    text: $draftMessage,
                    attachments: selectedAttachments,
                    isEnabled: !viewModel.isLoadingModel
                        && !viewModel.isBenchmarking
                        && !viewModel.isUnloadingModel
                        && !viewModel.isResettingConversation
                        && !isExtractingAttachments,
                    isGenerating: viewModel.isGenerating,
                    slashSuggestions: activeSlashSuggestions,
                    focusTrigger: composerFocusTrigger,
                    onSend: { sendDraftMessage(for: model) },
                    onStop: stopGenerationAction,
                    isEditing: editingMessageID != nil,
                    onChoosePrompt: { draftMessage = $0 },
                    onCancelEdit: cancelEditing,
                    onPickDocuments: importDocuments,
                    onRemoveAttachment: { attachmentID in
                        selectedAttachments.removeAll { $0.id == attachmentID }
                    },
                    onImportFailure: viewModel.reportError,
                    onVoiceInput: onVoiceInput,
                    isVoiceInputActive: isVoiceInputActive,
                    onActivity: viewModel.recordModelActivity
                )
            }
            .frame(maxWidth: LocalMLXTheme.contentWidth)
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity)
        }
    }

    private func stopGenerationAction() {
        Task {
            isStoppingGeneration = true
            await viewModel.stopGeneration()
            isStoppingGeneration = false
        }
    }

    private func applyWorkspaceSelection(attachments: [DocumentAttachment], query: String) {
        viewModel.recordModelActivity()
        draftMessage = query
        composerFocusTrigger += 1
        var knownKeys = Set(selectedAttachments.map { "\($0.fileName.lowercased())|\($0.format.rawValue)" })
        let uniqueAttachments = attachments.filter { attachment in
            knownKeys.insert("\(attachment.fileName.lowercased())|\(attachment.format.rawValue)").inserted
        }
        let availableSlots = max(4 - selectedAttachments.count, 0)
        selectedAttachments.append(contentsOf: uniqueAttachments.prefix(availableSlots))
        if uniqueAttachments.count > availableSlots {
            viewModel.reportError(localizedString("Only four documents can be attached to a single message.", locale: locale))
        }
    }

    private func sendDraftMessage(for model: LocalModel) {
        let rawDraft = draftMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawDraft.isEmpty else { return }

        switch SlashCommandParser.parse(rawDraft) {
        case .notACommand:
            dispatchPrompt(rawDraft, for: model, settings: generationSettings.settings)

        case .escapedText(let literal):
            dispatchPrompt(literal, for: model, settings: generationSettings.settings)

        case .unknownCommand(let token):
            showFeedback(
                icon: "exclamationmark.circle",
                isWarning: true,
                message: localizedString("Unknown command: \(token) — type /help", locale: locale)
            )
            composerFocusTrigger += 1

        case .invocation(let invocation):
            handleSlashCommand(invocation, rawDraft: rawDraft, for: model)
        }
    }

    private func handleSlashCommand(
        _ invocation: SlashCommandInvocation,
        rawDraft: String,
        for model: LocalModel
    ) {
        switch invocation.command {
        case .offthink:
            if let inlinePrompt = invocation.argument {
                var perTurnSettings = generationSettings.settings
                perTurnSettings.enableThinking = false
                showFeedback(
                    icon: "bolt.fill",
                    message: localizedString("Sent in fast mode (thinking off for this turn).", locale: locale)
                )
                dispatchPrompt(inlinePrompt, for: model, settings: perTurnSettings)
            } else {
                generationSettings.setEnableThinking(false)
                draftMessage = ""
                showFeedback(
                    icon: "bolt.fill",
                    message: localizedString("Fast mode enabled (thinking off).", locale: locale)
                )
                composerFocusTrigger += 1
            }

        case .onthink:
            if let inlinePrompt = invocation.argument {
                var perTurnSettings = generationSettings.settings
                perTurnSettings.enableThinking = true
                showFeedback(
                    icon: "brain.head.profile",
                    message: localizedString("Sent with thinking enabled for this turn.", locale: locale)
                )
                dispatchPrompt(inlinePrompt, for: model, settings: perTurnSettings)
            } else {
                generationSettings.setEnableThinking(true)
                draftMessage = ""
                showFeedback(
                    icon: "brain.head.profile",
                    message: localizedString("Thinking mode enabled.", locale: locale)
                )
                composerFocusTrigger += 1
            }

        case .new, .clear:
            draftMessage = ""
            selectedAttachments = []
            editingMessageID = nil
            Task {
                await viewModel.newConversation()
                showFeedback(
                    icon: "square.and.pencil",
                    message: localizedString("Started a new conversation.", locale: locale)
                )
                composerFocusTrigger += 1
            }

        case .discover:
            draftMessage = ""
            (onOpenDiscover ?? onOpenModels)()

        case .model:
            guard let query = invocation.argument else {
                draftMessage = ""
                onOpenModels()
                return
            }
            if let exactMatch = library.models.first(where: { $0.name.caseInsensitiveCompare(query) == .orderedSame }) {
                library.selectModel(exactMatch)
                draftMessage = ""
                if !viewModel.isGenerating {
                    Task { await loadModel(exactMatch) }
                }
                showFeedback(
                    icon: "cpu",
                    message: localizedString("Switched model to \(exactMatch.name).", locale: locale)
                )
                return
            }
            let partialMatches = library.models.filter { $0.name.localizedStandardContains(query) }
            if partialMatches.count == 1, let match = partialMatches.first {
                library.selectModel(match)
                draftMessage = ""
                if !viewModel.isGenerating {
                    Task { await loadModel(match) }
                }
                showFeedback(
                    icon: "cpu",
                    message: localizedString("Switched model to \(match.name).", locale: locale)
                )
            } else {
                draftMessage = rawDraft
                showFeedback(
                    icon: "exclamationmark.circle",
                    isWarning: true,
                    message: partialMatches.isEmpty
                        ? localizedString("No local model matches \"\(query)\".", locale: locale)
                        : localizedString("Multiple models match \"\(query)\"; refine the name or use /model.", locale: locale)
                )
                composerFocusTrigger += 1
            }

        case .bench:
            draftMessage = ""
            Task {
                if viewModel.loadedModelID != model.id {
                    await loadModel(model)
                }
                guard viewModel.loadedModelID == model.id else { return }
                if let result = await viewModel.runModelBenchmark(settings: generationSettings.settings) {
                    let speedText = (result.generationTokensPerSecond ?? 0).formatted(
                        .number.precision(.fractionLength(1)).locale(locale)
                    )
                    let ttftText = (result.timeToFirstToken ?? 0).formatted(
                        .number.precision(.fractionLength(2)).locale(locale)
                    )
                    isInspectorPresented = true
                    showFeedback(
                        icon: "speedometer",
                        message: localizedString("Benchmark: \(speedText) tok/s · TTFT \(ttftText) s", locale: locale)
                    )
                }
            }

        case .unload:
            draftMessage = ""
            Task {
                if await viewModel.unloadModel() {
                    showFeedback(
                        icon: "eject",
                        message: localizedString("Model unloaded from GPU memory.", locale: locale)
                    )
                }
            }

        case .system:
            guard let argument = invocation.argument else {
                draftMessage = ""
                draftSystemInstruction = viewModel.currentSystemInstruction
                isInstructionsPresented = true
                return
            }
            let cleanedArgument = (argument.lowercased() == "clear" || argument == "-") ? "" : argument
            draftMessage = ""
            Task {
                await viewModel.updateSystemInstruction(cleanedArgument)
                showFeedback(
                    icon: "text.alignleft",
                    message: localizedString(
                        cleanedArgument.isEmpty
                            ? "Conversation instructions cleared."
                            : "Conversation instructions updated.",
                        locale: locale
                    )
                )
                composerFocusTrigger += 1
            }

        case .temp:
            guard let argument = invocation.argument else {
                draftMessage = ""
                let formatted = generationSettings.settings.temperature.formatted(
                    .number.precision(.fractionLength(2)).locale(locale)
                )
                showFeedback(
                    icon: "thermometer.medium",
                    message: localizedString("Current temperature: \(formatted)", locale: locale)
                )
                composerFocusTrigger += 1
                return
            }
            if let parsedTemp = SlashCommandParser.parseTemperature(argument) {
                generationSettings.setTemperature(parsedTemp)
                draftMessage = ""
                let formatted = parsedTemp.formatted(
                    .number.precision(.fractionLength(2)).locale(locale)
                )
                showFeedback(
                    icon: "thermometer.medium",
                    message: localizedString("Temperature set to \(formatted).", locale: locale)
                )
            } else {
                draftMessage = rawDraft
                showFeedback(
                    icon: "exclamationmark.circle",
                    isWarning: true,
                    message: localizedString("Enter a temperature between 0.0 and 2.0 (example: /temp 0.4).", locale: locale)
                )
            }
            composerFocusTrigger += 1

        case .profile:
            guard let argument = invocation.argument else {
                draftMessage = ""
                let title = profileDisplayTitle(generationSettings.settings.performanceProfile)
                showFeedback(
                    icon: "gauge.with.dots.needle.67percent",
                    message: localizedString("Current MLX profile: \(title)", locale: locale)
                )
                composerFocusTrigger += 1
                return
            }
            if let parsedProfile = SlashCommandParser.parseProfile(argument) {
                generationSettings.setPerformanceProfile(parsedProfile)
                draftMessage = ""
                let title = profileDisplayTitle(parsedProfile)
                showFeedback(
                    icon: "gauge.with.dots.needle.67percent",
                    message: localizedString("MLX profile set to \(title).", locale: locale)
                )
            } else {
                draftMessage = rawDraft
                showFeedback(
                    icon: "exclamationmark.circle",
                    isWarning: true,
                    message: localizedString("Unknown profile. Use balanced, max, or low.", locale: locale)
                )
            }
            composerFocusTrigger += 1

        case .keepalive:
            guard let argument = invocation.argument else {
                draftMessage = ""
                let seconds = viewModel.currentAutoUnloadIntervalSeconds
                let label = keepAliveDisplayText(seconds)
                showFeedback(
                    icon: "clock.arrow.2.circlepath",
                    message: localizedString("Current keep-alive: \(label)", locale: locale)
                )
                composerFocusTrigger += 1
                return
            }
            if let parsedSeconds = SlashCommandParser.parseKeepAliveSeconds(argument) {
                viewModel.setAutoUnloadInterval(parsedSeconds)
                draftMessage = ""
                let label = keepAliveDisplayText(parsedSeconds)
                showFeedback(
                    icon: "clock.arrow.2.circlepath",
                    message: localizedString("Keep-alive set to \(label).", locale: locale)
                )
            } else {
                draftMessage = rawDraft
                showFeedback(
                    icon: "exclamationmark.circle",
                    isWarning: true,
                    message: localizedString("Use 5m, 15m, 30m, 1h, or never.", locale: locale)
                )
            }
            composerFocusTrigger += 1

        case .export:
            draftMessage = ""
            guard let snapshot = viewModel.currentConversationSnapshot() else {
                showFeedback(
                    icon: "square.and.arrow.up",
                    isWarning: true,
                    message: localizedString("There are no messages to export yet.", locale: locale)
                )
                return
            }
            let markdown = LocalConversationStore.markdown(for: snapshot)
            exportDocument = ConversationMarkdownExportDocument(text: markdown)
            let sanitizedTitle = snapshot.title
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            exportFilename = "\(sanitizedTitle.isEmpty ? "Conversation" : sanitizedTitle).md"
            isExportSheetPresented = true

        case .inspector:
            draftMessage = ""
            isInspectorPresented.toggle()
            composerFocusTrigger += 1

        case .help:
            draftMessage = ""
            isSlashHelpPresented = true
        }
    }

    private func profileDisplayTitle(_ profile: MLXPerformanceProfile) -> String {
        switch profile {
        case .balanced: localizedString("Balanced", locale: locale)
        case .maxPerformance: localizedString("Max Speed", locale: locale)
        case .lowMemory: localizedString("Low Memory", locale: locale)
        }
    }

    private func keepAliveDisplayText(_ seconds: Int) -> String {
        if seconds <= 0 {
            return localizedString("Never unload", locale: locale)
        }
        let minutes = max(1, seconds / 60)
        return localizedString("\(minutes) min", locale: locale)
    }

    private func dispatchPrompt(
        _ prompt: String,
        for model: LocalModel,
        settings: GenerationSettings
    ) {
        let attachments = selectedAttachments
        let targetEditID = editingMessageID
        draftMessage = ""
        selectedAttachments = []
        editingMessageID = nil

        Task {
            if viewModel.loadedModelID != model.id {
                await loadModel(model)
            }
            guard viewModel.loadedModelID == model.id else {
                draftMessage = prompt
                selectedAttachments = attachments
                editingMessageID = targetEditID
                return
            }
            if let targetEditID {
                await viewModel.editPrompt(
                    messageID: targetEditID,
                    newContent: prompt,
                    attachments: attachments,
                    settings: settings
                )
            } else {
                await viewModel.send(
                    prompt,
                    attachments: attachments,
                    settings: settings
                )
            }
        }
    }

    private func showFeedback(icon: String, isWarning: Bool = false, message: String) {
        feedbackDismissTask?.cancel()
        let nextBanner = ChatFeedbackBannerState(
            id: UUID(),
            icon: icon,
            message: message,
            isWarning: isWarning
        )
        withAnimation(.easeOut(duration: 0.2)) {
            feedbackBanner = nextBanner
        }
        feedbackDismissTask = Task {
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                if feedbackBanner?.id == nextBanner.id {
                    feedbackBanner = nil
                }
            }
        }
    }

    private func importDocuments(from urls: [URL]) {
        guard !isExtractingAttachments else { return }
        viewModel.recordModelActivity()
        isExtractingAttachments = true
        Task {
            defer { isExtractingAttachments = false }
            let extractor = LocalDocumentExtractor()
            let preferVision = library.selectedModel?.kind == .vision
            var imported: [DocumentAttachment] = []
            let availableSlots = max(4 - selectedAttachments.count, 0)
            let acceptedURLs = Array(urls.prefix(availableSlots))
            for url in acceptedURLs {
                do {
                    imported.append(try await extractor.extract(from: url, preferVisionPixelsOnly: preferVision))
                } catch {
                    viewModel.reportError(error.localizedDescription)
                }
            }

            var seenNames = Set(selectedAttachments.map { "\($0.fileName.lowercased())|\($0.format.rawValue)" })
            let uniqueAttachments = imported.filter { candidate in
                let key = "\(candidate.fileName.lowercased())|\(candidate.format.rawValue)"
                return seenNames.insert(key).inserted
            }
            selectedAttachments.append(contentsOf: uniqueAttachments.prefix(availableSlots))
            if urls.count > acceptedURLs.count || uniqueAttachments.count > availableSlots {
                viewModel.reportError(
                    localizedString("Only four documents can be attached to a single message.", locale: locale)
                )
            }
            viewModel.recordModelActivity()
        }
    }

    private func beginEditing(_ message: ChatMessage) {
        draftMessage = message.content
        selectedAttachments = message.attachments ?? []
        editingMessageID = message.id
        composerFocusTrigger += 1
    }

    private func cancelEditing() {
        draftMessage = ""
        selectedAttachments = []
        editingMessageID = nil
    }

    private var inspectorContent: some View {
        ChatInspectorView(
            selectedModel: library.selectedModel,
            availableModels: library.models,
            viewModel: viewModel,
            generationSettings: generationSettings,
            onOpenModels: onOpenModels,
            onReloadDraftModel: {
                guard let active = library.selectedModel else { return }
                Task {
                    _ = await viewModel.unloadModel()
                    await loadModel(active)
                }
            }
        )
    }

    private func loadModel(_ model: LocalModel) async {
        do {
            library.clearError()
            let directoryURL = try await library.directoryURL(for: model)
            var draftURL: URL?
            if model.kind == .text,
               let draftID = generationSettings.settings.draftModelID,
               draftID != model.id,
               let draftModel = library.models.first(where: { $0.id == draftID && $0.kind == .text }) {
                draftURL = try? await library.directoryURL(for: draftModel)
            }
            await viewModel.load(
                modelID: model.id,
                name: model.name,
                directoryURL: directoryURL,
                kind: model.kind,
                performanceProfile: generationSettings.settings.performanceProfile,
                draftModelURL: draftURL,
                initialSettings: generationSettings.settings
            )
        } catch {
            library.report(error)
        }
    }
}
