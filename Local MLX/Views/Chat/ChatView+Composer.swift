import SwiftUI

/// The floating composer and its accessories.
extension ChatView {
    var activeSlashSuggestions: [SlashCommandSuggestion] {
        SlashCommandParser.suggestions(
            for: draftMessage,
            models: library.models,
            activeModelID: library.selectedModelID,
            skills: viewModel.installedSkills,
            activeSkillIDs: Set(viewModel.activeSkillIDs)
        )
    }

    func composerPanel(for model: LocalModel?) -> some View {
        VStack(spacing: LocalMLXTheme.Spacing.sm) {
            if let approval = viewModel.pendingMCPApproval {
                ChatMCPApprovalCard(
                    approval: approval,
                    onAllow: {
                        Task { await viewModel.approvePendingMCPToolCall(settings: generationSettings.settings) }
                    },
                    onDecline: { viewModel.rejectPendingMCPToolCall() }
                )
            }

            if let feedbackBanner {
                ComposerFeedbackBanner(state: feedbackBanner) {
                    self.feedbackBanner = nil
                    feedbackDismissTask?.cancel()
                } onUndo: {
                    guard let id = feedbackBanner.undoMemoryID else { return }
                    feedbackDismissTask?.cancel()
                    self.feedbackBanner = nil
                    Task { await viewModel.forgetMemory(id: id) }
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: ChatStyle.columnWidth)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            // The model choice card needs the room, and no prompt can run without a model.
            if !viewModel.hasMessages && isCompactWidth && !needsModelChoice {
                suggestionChips
            }

            ChatComposerCard(
                text: Binding(get: { composer.text }, set: { composer.text = $0 }),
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
                savedPrompts: savedPrompts,
                onSavePrompt: savePrompt,
                onCancelEdit: cancelEditing,
                onPickDocuments: importDocuments,
                onRemoveAttachment: { attachmentID in
                    selectedAttachments.removeAll { $0.id == attachmentID }
                },
                onImportFailure: viewModel.reportError,
                onVoiceInput: onVoiceInput,
                isVoiceInputActive: isVoiceInputActive,
                onActivity: viewModel.recordModelActivity,
                onPickImages: importImages,
                isImportingImages: imageImportTask != nil,
                onCancelImageImport: cancelImageImport,
                onUseWorkspace: applyWorkspaceSelection,
                onAddTranscript: { applyWorkspaceSelection(attachments: [$0], query: draftMessage) },
                onVoiceConversation: onVoiceConversation,
                onEditPrevious: {
                    guard !viewModel.isBusy, let last = viewModel.messages.last(where: { $0.role == .user }) else { return }
                    beginEditing(last)
                }
            ) {
                ChatWebSearchButton(viewModel: viewModel)
                ChatMCPToolsButton(viewModel: viewModel)
            } trailingAccessory: {
                modelMenu
            } footer: {
                ChatComposerContextBar(
                    viewModel: viewModel,
                    settings: generationSettings.settings,
                    modelKind: model?.kind ?? .text,
                    selectedAttachments: selectedAttachments,
                    // Image imports show their own progress and Cancel button in the composer.
                    isExtracting: isExtractingAttachments && imageImportTask == nil,
                    onShowInstructions: {
                        draftSystemInstruction = viewModel.currentSystemInstruction
                        isInstructionsPresented = true
                    },
                    onShowInspector: { isInspectorPresented = true },
                    onOpenSkills: onOpenSkills,
                    onOpenRuntimeSettings: onOpenRuntimeSettings
                )
            }
            // Wider than the reading column by the card's padding, so their texts line up.
            .frame(maxWidth: ChatStyle.columnWidth + LocalMLXTheme.Spacing.lg * 2)
            .padding(.horizontal, composerMargin)
            .padding(.bottom, composerMargin)
            .frame(maxWidth: .infinity)

            if !viewModel.hasMessages && !isCompactWidth && !needsModelChoice {
                suggestionChips
            }
        }
        .background {
            // The transcript fades out before it reaches the strip.
            if viewModel.hasMessages {
                LinearGradient(
                    stops: [
                        .init(color: LocalMLXTheme.canvasBackground.opacity(0), location: 0),
                        .init(color: LocalMLXTheme.canvasBackground, location: 0.35),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
            }
        }
    }

    private var composerMargin: CGFloat {
        isCompactWidth ? LocalMLXTheme.Spacing.md : LocalMLXTheme.Spacing.lg
    }

    var suggestionChips: some View {
        ChatSuggestionChips(
            onChoosePrompt: { prompt in
                draftMessage = prompt
                composerFocusTrigger += 1
            },
            onShowSlashHelp: { isSlashHelpPresented = true }
        )
    }

    var modelMenu: some View {
        ComposerModelMenu(
            selectedModel: library.selectedModel,
            conversationModelName: viewModel.conversationModelName,
            models: library.models,
            isDisabled: library.isLoading || viewModel.isBusy,
            isModelLoaded: library.selectedModel.map { viewModel.loadedModelID == $0.id } ?? false,
            isLoadingModel: viewModel.isLoadingModel,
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
}

/// The feedback banner, dismissed without animation under Reduce Motion.
private struct ComposerFeedbackBanner: View {
    let state: ChatFeedbackBannerState
    let onDismiss: () -> Void
    let onUndo: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ChatFeedbackBannerView(state: state) {
            withAnimation(LocalMLXTheme.Motion.resolved(LocalMLXTheme.Motion.quick, reduceMotion: reduceMotion)) {
                onDismiss()
            }
        } onUndo: {
            onUndo()
        }
    }
}
