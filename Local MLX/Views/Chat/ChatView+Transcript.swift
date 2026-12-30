import SwiftUI

/// Banners, empty state and transcript shown behind the composer.
extension ChatView {
    /// An empty conversation with no model selected cannot send anything yet.
    var needsModelChoice: Bool {
        viewModel.messages.isEmpty
            && library.selectedModel == nil
            && !library.isLoading
            && !viewModel.isLoadingModel
    }

    @ViewBuilder
    func conversationWorkspaceContent(selectedModel: LocalModel?) -> some View {
        if viewModel.isLoadingModel, let progress = viewModel.modelLoadProgress {
            ChatModelLoadingBanner(progress: progress) {
                viewModel.cancelModelLoad()
                // If the previous model is still in memory, show it as selected again.
                let keptModels = library.models + [.appleIntelligence]
                if let kept = keptModels.first(where: { $0.id == viewModel.loadedModelID }) {
                    library.selectModel(kept)
                }
            }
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
                  originalID != LocalModel.appleIntelligenceID,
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

        // A comparison keeps running when its screen is left, and the chat waits for it.
        if viewModel.operationState == .comparing {
            LocalMLXInlineNotice(
                tone: .info,
                message: localizedString("A model comparison is running. Chat resumes when it finishes.", locale: locale)
            )
            .frame(maxWidth: ChatStyle.columnWidth)
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }

        if needsModelChoice {
            ChatModelChoiceCard(
                appleAvailability: .current,
                installedModels: library.models,
                recommendations: DeviceModelRecommendations.models(),
                isHighlighted: isModelChoiceHighlighted,
                onSelectModel: { model in
                    library.selectModel(model)
                    viewModel.clearModelLoadError()
                    composerFocusTrigger += 1
                },
                onBrowseModels: onOpenDiscover ?? onOpenModels
            )
        } else if viewModel.messages.isEmpty {
            ChatHomeHero(isPrivate: viewModel.isPrivateChat)
        } else {
            ChatTranscriptView(
                messages: viewModel.messages,
                isGenerating: viewModel.isGenerating,
                isThinking: viewModel.isThinking,
                isSearchingWeb: viewModel.isSearchingWeb,
                isSummarizing: viewModel.isSummarizingContext,
                summarizedMessageCount: viewModel.summarizedMessageCount,
                isBusy: viewModel.isBusy,
                editingMessageID: editingMessageID,
                activeModelName: viewModel.loadedModelName ?? selectedModel?.name ?? viewModel.conversationModelName ?? localizedString("Local Model", locale: locale),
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
                onContinueReply: {
                    Task {
                        guard let model = selectedModel ?? library.models.first else { return }
                        if viewModel.loadedModelID != model.id {
                            await loadModel(model)
                        }
                        guard viewModel.loadedModelID == model.id else { return }
                        // Sent directly so the draft and pending attachments stay in the composer.
                        await viewModel.send(
                            localizedString("Continue exactly where you stopped.", locale: locale),
                            settings: generationSettings.settings
                        )
                    }
                },
                onBranch: viewModel.isPrivateChat ? nil : { message in
                    Task { await viewModel.branchConversation(through: message.id) }
                },
                onQuote: { message in
                    draftMessage = ChatQuote.block(for: message.content) + draftMessage
                    composerFocusTrigger += 1
                },
                onRemember: viewModel.isPrivateChat ? nil : { message in
                    Task { await viewModel.remember(message.content) }
                },
                onFollowUp: viewModel.loadedModelID == nil ? nil : { followUp in
                    // Sent directly so the draft and pending attachments stay in the composer.
                    Task { await viewModel.send(followUp.prompt, settings: generationSettings.settings) }
                },
                speechCoordinator: .shared,
                findTarget: find.target,
                prefillProgress: viewModel.isGenerating ? viewModel.prefillProgress : nil
            )
            .safeAreaInset(edge: .top, spacing: 0) {
                if find.isPresented {
                    ChatFindBar(find: find, viewModel: viewModel)
                }
            }
        }
    }
}
