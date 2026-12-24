import SwiftUI

/// Banners, empty state and transcript shown behind the composer.
extension ChatView {
    @ViewBuilder
    func conversationWorkspaceContent(selectedModel: LocalModel?) -> some View {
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
}
