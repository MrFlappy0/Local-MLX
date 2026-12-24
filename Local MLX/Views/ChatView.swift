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
    let onOpenSkills: (() -> Void)?
    let onVoiceInput: ((Binding<String>) -> Void)?
    let isVoiceInputActive: Bool
    let externalFocusTrigger: Int
    let autoLoadsSelectedModel: Bool
    @Binding private var workspaceHandoff: ChatWorkspaceHandoff?
    @Binding private var pendingPromptDraft: String?
    @Binding var isInspectorPresented: Bool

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
        autoLoadsSelectedModel: Bool = false,
        onOpenDiscover: (() -> Void)? = nil,
        onOpenModels: @escaping () -> Void,
        onOpenSkills: (() -> Void)? = nil
    ) {
        self.library = library
        self.viewModel = viewModel
        self.generationSettings = generationSettings
        self.onVoiceInput = onVoiceInput
        self.isVoiceInputActive = isVoiceInputActive
        self.externalFocusTrigger = externalFocusTrigger
        self.autoLoadsSelectedModel = autoLoadsSelectedModel
        self._workspaceHandoff = workspaceHandoff
        self._pendingPromptDraft = pendingPromptDraft
        self._isInspectorPresented = isInspectorPresented
        self.onOpenDiscover = onOpenDiscover
        self.onOpenModels = onOpenModels
        self.onOpenSkills = onOpenSkills
    }

    @Environment(\.locale) var locale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State var draftMessage = ""
    @State var selectedAttachments: [DocumentAttachment] = []
    @State private var isExtractingAttachments = false
    @State var isInstructionsPresented = false
    @State private var isWorkspacePresented = false
    @State var isSlashHelpPresented = false
    @State var draftSystemInstruction = ""
    @State var editingMessageID: UUID?
    @State private var isStoppingGeneration = false
    @State var composerFocusTrigger = 0
    @State private var feedbackBanner: ChatFeedbackBannerState?
    @State private var feedbackDismissTask: Task<Void, Never>?
    @State var exportDocument: ConversationMarkdownExportDocument?
    @State var exportFilename = "Conversation.md"
    @State var isExportSheetPresented = false

    private var activeSlashSuggestions: [SlashCommandSuggestion] {
        SlashCommandParser.suggestions(
            for: draftMessage,
            models: library.models,
            activeModelID: library.selectedModelID,
            skills: viewModel.installedSkills,
            activeSkillIDs: Set(viewModel.activeSkillIDs)
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            if let prefillProgress = viewModel.prefillProgress, viewModel.isGenerating {
                ProgressView(value: prefillProgress)
                    .progressViewStyle(.linear)
                    .tint(LocalMLXTheme.accent)
                    .accessibilityLabel("Prefilling prompt")
            }

            if library.isLoading && !viewModel.hasOpenConversation {
                ProgressView("Loading Models")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // The composer floats over the transcript: messages scroll beneath it and
                // SwiftUI keeps it above the keyboard on iOS without a manual offset.
                ChatScreen(centersComposer: viewModel.messages.isEmpty && !isCompactWidth) {
                    conversationWorkspaceContent(selectedModel: library.selectedModel)
                } composer: {
                    composerPanel(for: library.selectedModel)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LocalMLXTheme.canvasBackground)
        .navigationTitle(viewModel.currentConversationTitle)
        .toolbar {
            ChatToolbarContent(
                isResettingConversation: viewModel.isResettingConversation,
                isStoppingGeneration: isStoppingGeneration,
                isGenerating: viewModel.isGenerating,
                isServingExternalRequest: viewModel.isServingExternalRequest,
                canStartNewConversation: ChatToolbarRules.canStartNewConversation(
                    messageCount: viewModel.messages.count,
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
                isCompact: isCompactWidth
            )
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
            guard autoLoadsSelectedModel, let model = library.selectedModel else { return }
            await loadModel(model)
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
        .onChange(of: viewModel.isGenerating) { _, isGenerating in
            if !isGenerating { isStoppingGeneration = false }
        }
        .onAppear {
            viewModel.recordModelActivity()
        }
        .onChange(of: draftMessage) { _, _ in
            viewModel.recordModelActivity()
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
    private func conversationWorkspaceContent(selectedModel: LocalModel?) -> some View {
        if viewModel.isLoadingModel {
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                Text("Loading Model")
                    .font(.caption.weight(.semibold))
                if let name = selectedModel?.name {
                    Text(name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.medium)
            .frame(maxWidth: LocalMLXTheme.chatComposerWidth)
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }

        if let loadError = viewModel.modelLoadError ?? library.errorMessage,
           !viewModel.isLoadingModel,
           (selectedModel.map { viewModel.loadedModelID != $0.id } ?? true) {
            ChatModelLoadErrorBanner(
                message: loadError,
                onRetry: selectedModel.map { target in
                    { Task { await loadModel(target) } }
                },
                onOpenModels: onOpenModels,
                onDismiss: {
                    viewModel.clearModelLoadError()
                    library.clearError()
                }
            )
            .padding(.horizontal, 16)
            .padding(.top, 8)
        } else if let originalName = viewModel.conversationModelName,
                  let originalID = viewModel.conversationModelID,
                  !library.models.contains(where: { $0.id == originalID }) {
            ChatMissingModelBanner(
                originalName: originalName,
                selectedModel: selectedModel,
                models: library.models,
                onSelectModel: { library.selectModel($0) },
                onFindModel: onOpenDiscover ?? onOpenModels
            )
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }

        if let chatError = viewModel.errorMessage {
            ChatErrorBanner(message: chatError, onDismiss: { viewModel.clearError() })
                .padding(.horizontal, 16)
                .padding(.top, 8)
        }

        if viewModel.messages.isEmpty {
            ChatHomeHero()
        } else {
            ChatTranscriptView(
                messages: viewModel.messages,
                isGenerating: viewModel.isGenerating,
                isThinking: viewModel.isThinking,
                isBusy: viewModel.isBusy,
                editingMessageID: editingMessageID,
                activeModelName: viewModel.loadedModelName ?? selectedModel?.name ?? viewModel.conversationModelName ?? "Local Model",
                availableModels: library.models,
                onEditMessage: beginEditing,
                onRegenerateMessage: { assistantMessage in
                    Task {
                        guard let targetModel = selectedModel ?? library.models.first else {
                            showFeedback(
                                icon: "cpu",
                                isWarning: true,
                                message: localizedString("Select or download a model before regenerating a response.", locale: locale)
                            )
                            return
                        }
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
                },
                speechCoordinator: .shared
            )
        }
    }

    private var suggestionChips: some View {
        ChatSuggestionChips(
            onChoosePrompt: { prompt in
                draftMessage = prompt
                composerFocusTrigger += 1
            },
            onShowSlashHelp: { isSlashHelpPresented = true }
        )
    }

    private var isCompactWidth: Bool {
        #if os(iOS)
        horizontalSizeClass == .compact
        #else
        false
        #endif
    }

    private var modelMenu: some View {
        ComposerModelMenu(
            selectedModel: library.selectedModel,
            conversationModelName: viewModel.conversationModelName,
            models: library.models,
            isDisabled: library.isLoading || viewModel.isBusy,
            isModelLoaded: library.selectedModel.map { viewModel.loadedModelID == $0.id } ?? false,
            isLoadingModel: viewModel.isLoadingModel,
            liveTokensPerSecond: viewModel.liveTokensPerSecond,
            isThinkingEnabled: generationSettings.settings.enableThinking,
            onToggleThinking: {
                let nextValue = !generationSettings.settings.enableThinking
                generationSettings.setEnableThinking(nextValue)
                showFeedback(
                    icon: nextValue ? "brain.head.profile" : "bolt.fill",
                    message: localizedString(
                        nextValue ? "Thinking mode enabled." : "Fast mode enabled (thinking off).",
                        locale: locale
                    )
                )
            },
            onSelectModel: { model in
                library.selectModel(model)
                viewModel.clearModelLoadError()
            },
            onLoadModel: {
                guard let model = library.selectedModel else { return }
                Task { await loadModel(model) }
            },
            onUnloadModel: {
                Task { _ = await viewModel.unloadModel() }
            },
            onOpenModels: onOpenModels,
            onOpenDiscover: onOpenDiscover
        )
    }

    private var mcpToolsButton: some View {
        Button {
            viewModel.isMCPToolsEnabled.toggle()
            if viewModel.isMCPToolsEnabled {
                Task { await viewModel.refreshMCPTools() }
            }
        } label: {
            Image(systemName: viewModel.isMCPToolsEnabled ? "checkmark.shield.fill" : "checkmark.shield")
                .foregroundStyle(viewModel.isMCPToolsEnabled ? LocalMLXTheme.accent : .primary)
                .frame(width: 34, height: 34)
                .background(
                    viewModel.isMCPToolsEnabled ? LocalMLXTheme.accentWash : LocalMLXTheme.subtleFill,
                    in: Circle()
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("Local MCP tools. Every call asks for your approval.")
        .accessibilityLabel("Enable Local MCP Tools")
        .accessibilityValue(viewModel.isMCPToolsEnabled ? "On" : "Off")
    }

    private func composerPanel(for model: LocalModel?) -> some View {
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
                    Text(LocalMCPClientService.displayTarget(for: approval.server))
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Text(approval.request.toolName)
                        .font(.subheadline.weight(.medium))
                    if !approval.descriptor.description.isEmpty {
                        Text(approval.descriptor.description)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("Server-provided descriptions and read-only claims are unverified. Review the full arguments before allowing this call once.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ScrollView {
                        Text("Arguments: \(approval.request.rawArgumentsJSON)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(maxHeight: 160)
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
                .frame(maxWidth: ChatStyle.columnWidth, alignment: .leading)
                .background(Color.orange.opacity(0.06), in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.large, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.large, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.28), lineWidth: 1)
                }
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
                .frame(maxWidth: ChatStyle.columnWidth)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            if viewModel.messages.isEmpty && isCompactWidth {
                suggestionChips
            }

            VStack(alignment: .leading, spacing: 8) {
                let activeSkills = viewModel.activeSkillsForCurrentConversation()
                let enabledSkills = viewModel.installedSkills.filter(\.isEnabled)
                let skillBudget = viewModel.skillContextBudget()
                if viewModel.contextTokenCount != nil || !viewModel.currentSystemInstruction.isEmpty || !activeSkills.isEmpty || (!viewModel.installedSkills.isEmpty && !viewModel.messages.isEmpty) || viewModel.activeToolWorkspaceName != nil || (!selectedAttachments.isEmpty && (model?.kind ?? .text) == .text) || isExtractingAttachments {
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) {
                            if !viewModel.installedSkills.isEmpty && (!viewModel.messages.isEmpty || !activeSkills.isEmpty) {
                                Menu {
                                    if enabledSkills.isEmpty {
                                        Text("No Enabled Skills")
                                    } else {
                                        ForEach(enabledSkills) { skill in
                                            let isActive = viewModel.activeSkillIDs.contains(skill.id)
                                            Button {
                                                Task { await viewModel.toggleConversationSkill(skill.id) }
                                            } label: {
                                                if isActive {
                                                    Label(skill.name, systemImage: "checkmark")
                                                } else {
                                                    Text(skill.name)
                                                }
                                            }
                                        }
                                    }
                                    if !activeSkills.isEmpty {
                                        Divider()
                                        Button("Clear Active Skills", role: .destructive) {
                                            Task { await viewModel.clearConversationSkills() }
                                        }
                                    }
                                    if let onOpenSkills {
                                        Divider()
                                        Button("Manage Skills…", action: onOpenSkills)
                                    }
                                } label: {
                                    Label(
                                        activeSkills.isEmpty
                                            ? "Skills"
                                            : "Skills (\(activeSkills.count) · ~\(skillBudget.estimatedTokens) tok)",
                                        systemImage: "sparkles.rectangle.stack"
                                    )
                                    .foregroundStyle(activeSkills.isEmpty ? AnyShapeStyle(.secondary) : AnyShapeStyle(LocalMLXTheme.accent))
                                }
                                .menuStyle(.borderlessButton)
                                .help("Attach reusable skills to this conversation without loading a model.")
                            }
                            if let contextTokenCount = viewModel.contextTokenCount {
                                Label(
                                    "Last prompt: \(contextTokenCount.formatted()) tokens",
                                    systemImage: "text.alignleft"
                                )
                                .help("Prompt tokens reported by the model for the most recent reply. This is not the model's total context limit.")
                            }
                            if !viewModel.currentSystemInstruction.isEmpty {
                                Button {
                                    draftSystemInstruction = viewModel.currentSystemInstruction
                                    isInstructionsPresented = true
                                } label: {
                                    Label("Custom Instructions", systemImage: "text.badge.star")
                                        .foregroundStyle(LocalMLXTheme.accent)
                                }
                                .buttonStyle(.plain)
                            }
                            if let workspaceName = viewModel.activeToolWorkspaceName {
                                Button {
                                    isInspectorPresented = true
                                } label: {
                                    Label(workspaceName, systemImage: "folder")
                                        .foregroundStyle(LocalMLXTheme.accent)
                                }
                                .buttonStyle(.plain)
                            }
                            if let imageAttachment = selectedAttachments.first(where: { $0.format == .image && $0.imageData != nil }),
                               (model?.kind ?? .text) == .text {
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

                ChatComposerCard(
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
                ) {
                    mcpToolsButton
                } trailingAccessory: {
                    modelMenu
                }
            }
            .frame(maxWidth: ChatStyle.columnWidth)
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity)

            if viewModel.messages.isEmpty && !isCompactWidth {
                suggestionChips
            }
        }
    }

    /// The "stopping" state lasts until generation really ends, not just until the stop call returns.
    private func stopGenerationAction() {
        guard viewModel.isGenerating, !isStoppingGeneration else { return }
        isStoppingGeneration = true
        Task {
            await viewModel.stopGeneration()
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

    private func sendDraftMessage(for model: LocalModel?) {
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

    func showFeedback(icon: String, isWarning: Bool = false, message: String) {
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

    func loadModel(_ model: LocalModel) async {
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
            viewModel.reportModelLoadError(error.localizedDescription)
        }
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
            autoLoadsSelectedModel: false,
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
            autoLoadsSelectedModel: false,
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
            autoLoadsSelectedModel: false,
            onOpenModels: {}
        )
    }
    #if os(macOS)
    .frame(width: 920, height: 640)
    #endif
}
