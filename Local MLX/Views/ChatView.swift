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

private struct ChatFeedbackBannerState: Equatable {
    let id: UUID
    let icon: String
    let message: String
    let isWarning: Bool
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
            var imported: [DocumentAttachment] = []
            let availableSlots = max(4 - selectedAttachments.count, 0)
            let acceptedURLs = Array(urls.prefix(availableSlots))
            for url in acceptedURLs {
                do {
                    imported.append(try await extractor.extract(from: url))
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

private struct ChatFeedbackBannerView: View {
    let state: ChatFeedbackBannerState
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: state.icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(state.isWarning ? .orange : LocalMLXTheme.accent)
            Text(state.message)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(2)
            Spacer(minLength: 4)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(LocalMLXTheme.cardBackground, in: Capsule())
        .overlay {
            Capsule().strokeBorder(
                state.isWarning ? Color.orange.opacity(0.35) : LocalMLXTheme.outline,
                lineWidth: 1
            )
        }
        .shadow(color: .black.opacity(0.05), radius: 5, y: 2)
    }
}

private struct SlashCommandHelpSheet: View {
    let onSelectCommand: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Prefix any message with / to control thinking, models, sampling, or export. Start with // to send a literal slash.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Section("Slash Commands") {
                    ForEach(SlashCommandKind.allCases) { command in
                        Button {
                            onSelectCommand(command.defaultInsertionText)
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: command.iconName)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(LocalMLXTheme.accent)
                                    .frame(width: 24)
                                    .padding(.top, 2)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(command.trigger)
                                            .font(.subheadline.weight(.semibold).monospaced())
                                            .foregroundStyle(.primary)
                                        if let hint = command.argumentHint {
                                            Text(hint)
                                                .font(.caption.monospaced())
                                                .foregroundStyle(.secondary)
                                        }
                                    }

                                    Text(localizedString(String.LocalizationValue(command.summaryLocalizationKey), locale: locale))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 3)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("Slash Commands")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 480)
        #endif
    }
}

private struct ConversationInstructionsSheet: View {
    @Binding var instruction: String
    let onSave: () -> Void
    let onCancel: () -> Void

    var body: some View {
        Form {
            Section {
                TextEditor(text: $instruction)
                    .frame(minHeight: 180)
                    .accessibilityLabel("Conversation Instructions")
                HStack {
                    Text("These instructions apply to this conversation and stay on this device.")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(instruction.count)/8,000")
                        .monospacedDigit()
                        .foregroundStyle(instruction.count > 8_000 ? Color.red : Color.secondary)
                }
                .font(.caption)
            } header: {
                Text("Conversation Instructions")
            }

            Section("Start from a preset") {
                Menu("Choose a preset") {
                    ForEach(ConversationInstructionPreset.allCases) { preset in
                        Button(preset.title) { instruction = preset.instructions }
                    }
                }
            }
        }
        .navigationTitle("Conversation Instructions")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", action: onCancel)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: onSave)
                    .disabled(instruction.count > 8_000)
            }
        }
    }
}

private struct ChatHeaderView: View {
    let selectedModel: LocalModel?
    let models: [LocalModel]
    let isDisabled: Bool
    let isModelLoaded: Bool
    let isLoadingModel: Bool
    let isGenerating: Bool
    let isThinking: Bool
    let isBenchmarking: Bool
    let isServingExternalRequest: Bool
    let isUnloadingModel: Bool
    let isResettingConversation: Bool
    let liveTokensPerSecond: Double?
    let loadedModelMemoryBytes: Int?
    let isThinkingEnabled: Bool
    let onToggleThinking: () -> Void
    let onSelectModel: (LocalModel) -> Void
    let onLoadModel: () -> Void
    let onUnloadModel: () -> Void
    let onOpenModels: () -> Void

    @Environment(\.locale) private var locale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    var body: some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(models) { model in
                    Button {
                        onSelectModel(model)
                    } label: {
                        if model.id == selectedModel?.id {
                            Label(model.name, systemImage: "checkmark")
                        } else {
                            Text(model.name)
                        }
                    }
                }

                Divider()

                Button(action: onOpenModels) {
                    Label("Manage Models", systemImage: "square.stack.3d.up")
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: selectedModel?.kind == .vision ? "eye.circle.fill" : "cpu.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LocalMLXTheme.accent)

                    if let selectedModel {
                        Text(selectedModel.name)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } else {
                        Text("Select a Model")
                            .font(.subheadline.weight(.semibold))
                    }

                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(LocalMLXTheme.cardBackground, in: Capsule())
                .overlay {
                    Capsule().strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
                }
            }
            .menuStyle(.borderlessButton)
            .disabled(isDisabled || models.isEmpty)
            .accessibilityHint("Choose a model for this conversation.")

            Spacer(minLength: 4)

            Button(action: onToggleThinking) {
                Group {
                    if isCompactWidth {
                        Image(systemName: isThinkingEnabled ? "sparkles" : "bolt")
                    } else {
                        Label(
                            isThinkingEnabled ? "Thinking On" : "Fast Mode",
                            systemImage: isThinkingEnabled ? "sparkles" : "bolt"
                        )
                    }
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(isThinkingEnabled ? LocalMLXTheme.accent : .secondary)
                .padding(.horizontal, isCompactWidth ? 8 : 10)
                .padding(.vertical, 5)
                .background(
                    isThinkingEnabled ? LocalMLXTheme.accentWash : LocalMLXTheme.cardBackground,
                    in: Capsule()
                )
                .overlay {
                    Capsule().strokeBorder(
                        isThinkingEnabled ? LocalMLXTheme.accentOutline : LocalMLXTheme.outline,
                        lineWidth: 1
                    )
                }
            }
            .buttonStyle(.plain)
            .disabled(isDisabled)
            .help("Toggle reasoning trace (or use /offthink and /onthink)")

            if let liveTokensPerSecond, (isGenerating || liveTokensPerSecond > 0) {
                let formatted = liveTokensPerSecond.formatted(
                    .number.precision(.fractionLength(1)).locale(locale)
                )
                LocalMLXMetricBadge(
                    text: isCompactWidth ? formatted : "\(formatted) tok/s",
                    symbol: "bolt.fill",
                    tint: isGenerating ? LocalMLXTheme.accent : .secondary
                )
            }

            if !isCompactWidth, let loadedModelMemoryBytes, loadedModelMemoryBytes > 0, isModelLoaded {
                LocalMLXMetricBadge(
                    text: ByteCountFormatter.string(fromByteCount: Int64(loadedModelMemoryBytes), countStyle: .memory),
                    symbol: "memorychip"
                )
                .help("Resident MLX tensor memory")
            }

            if !isCompactWidth {
                statusIndicator
            }

            if isModelLoaded {
                Button(action: onUnloadModel) {
                    Image(systemName: "eject")
                        .font(.caption.weight(.semibold))
                        .frame(width: 28, height: 28)
                        .background(LocalMLXTheme.cardBackground, in: Circle())
                        .overlay {
                            Circle().strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .disabled(isDisabled || isUnloadingModel)
                .help("Unload the selected model to release memory.")
                .accessibilityLabel("Unload Model")
            } else if selectedModel != nil, !isLoadingModel, !isResettingConversation, !isUnloadingModel {
                Button(action: onLoadModel) {
                    Image(systemName: "arrow.down.circle")
                        .font(.caption.weight(.semibold))
                        .frame(width: 28, height: 28)
                        .background(LocalMLXTheme.cardBackground, in: Circle())
                        .overlay {
                            Circle().strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .disabled(isDisabled)
                .help("Load the selected model into memory.")
                .accessibilityLabel("Load Model")
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var statusIndicator: some View {
        if isLoadingModel {
            LocalMLXStatusPill(title: "Loading Model", symbol: "arrow.triangle.2.circlepath", tint: .orange)
        } else if isBenchmarking {
            LocalMLXStatusPill(title: "Benchmarking…", symbol: "speedometer", tint: LocalMLXTheme.accent)
        } else if isUnloadingModel {
            LocalMLXStatusPill(title: "Unloading Model", symbol: "eject", tint: .secondary)
        } else if isResettingConversation {
            LocalMLXStatusPill(title: "Starting a New Conversation", symbol: "arrow.clockwise", tint: .secondary)
        } else if isServingExternalRequest {
            LocalMLXStatusPill(title: "Serving Local API", symbol: "network")
        } else if isGenerating {
            LocalMLXStatusPill(
                title: isThinking ? "Thinking" : "Generating",
                symbol: isThinking ? "sparkles" : "waveform",
                tint: LocalMLXTheme.accent
            )
        } else if isModelLoaded {
            LocalMLXStatusPill(title: "On Device", symbol: "checkmark.circle.fill")
        } else if selectedModel != nil {
            LocalMLXStatusPill(title: "Model Unloaded", symbol: "memorychip", tint: .secondary)
        }
    }
}

private struct ChatEmptyState: View {
    let onOpenDiscover: () -> Void
    let onOpenModels: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 14) {
                    Image(systemName: "cpu.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(LocalMLXTheme.accent)
                        .frame(width: 52, height: 52)
                        .background(
                            LocalMLXTheme.accentWash,
                            in: RoundedRectangle(cornerRadius: LocalMLXTheme.mediumCornerRadius, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: LocalMLXTheme.mediumCornerRadius, style: .continuous)
                                .strokeBorder(LocalMLXTheme.accentOutline, lineWidth: 1)
                        }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Start with a local model")
                            .font(.title2.weight(.bold))
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Choose or import a model to start chatting privately on this device.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: 12) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Your conversations stay on this device")
                                .font(.subheadline.weight(.semibold))
                            Text("Model discovery and downloads use the network. Once available, models run locally.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } icon: {
                        Image(systemName: "lock.shield")
                            .foregroundStyle(LocalMLXTheme.accent)
                    }

                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Models can support text or vision")
                                .font(.subheadline.weight(.semibold))
                            Text("Choose a model marked Vision to discuss image content. MLX checks its architecture, tokenizer, tensors, and memory when it loads.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } icon: {
                        Image(systemName: "eye")
                            .foregroundStyle(LocalMLXTheme.accent)
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        Button(action: onOpenDiscover) {
                            Label("Browse Hugging Face", systemImage: "globe")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LocalMLXTheme.accent)
                        .controlSize(.large)

                        Button(action: onOpenModels) {
                            Label("Manage Models", systemImage: "square.stack.3d.up")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Button(action: onOpenDiscover) {
                            Label("Browse Hugging Face", systemImage: "globe")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LocalMLXTheme.accent)
                        .controlSize(.large)

                        Button(action: onOpenModels) {
                            Label("Manage Models", systemImage: "square.stack.3d.up")
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 560, alignment: .leading)
            .localMLXSurface(cornerRadius: LocalMLXTheme.cardCornerRadius)
            .padding(24)
            .frame(maxWidth: .infinity, minHeight: 420, alignment: .center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ChatReadyState: View {
    let modelName: String
    let isModelLoaded: Bool
    let onChoosePrompt: (String) -> Void
    let onShowSlashHelp: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private let starterTemplates: [ChatPromptTemplate] = [
        .summarize,
        .explainCode,
        .improveWriting,
        .makePlan
    ]

    private var gridColumns: [GridItem] {
        #if os(macOS)
        return [
            GridItem(.flexible(minimum: 240), spacing: 12, alignment: .leading),
            GridItem(.flexible(minimum: 240), spacing: 12, alignment: .leading)
        ]
        #else
        if horizontalSizeClass == .regular {
            return [
                GridItem(.flexible(minimum: 240), spacing: 12, alignment: .leading),
                GridItem(.flexible(minimum: 240), spacing: 12, alignment: .leading)
            ]
        }
        return [GridItem(.flexible(), alignment: .leading)]
        #endif
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Label(
                            isModelLoaded ? "Ready on this device" : "Model will load when you send",
                            systemImage: isModelLoaded ? "checkmark.circle.fill" : "memorychip"
                        )
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)

                        Text("·")
                            .foregroundStyle(.tertiary)

                        Text(modelName)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Text("What would you like to work on?")
                        .font(.largeTitle.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Start with a shortcut or write your own request.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                LazyVGrid(
                    columns: gridColumns,
                    alignment: .leading,
                    spacing: 12
                ) {
                    ForEach(starterTemplates) { template in
                        Button {
                            onChoosePrompt(template.prompt)
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: template.symbol)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(LocalMLXTheme.accent)
                                    .frame(width: 24, height: 24)
                                    .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(template.title)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text(template.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 13)
                            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
                            .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
                            .contentShape(RoundedRectangle(cornerRadius: LocalMLXTheme.mediumCornerRadius, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .help("Insert this prompt in the message field")
                    }
                }

                HStack(spacing: 12) {
                    Button(action: onShowSlashHelp) {
                        Label("Type /offthink, /onthink, /temp, or /help in the composer", systemImage: "apple.terminal")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(28)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity, minHeight: 360, alignment: .center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
