import Foundation

nonisolated enum VoiceConversationError: LocalizedError, Equatable, Sendable {
    case noModel
    case busy
    case needsApproval
    case noReply(String?)

    var errorDescription: String? {
        switch self {
        case .noModel:
            localizedString("Choose a model in the chat before starting a voice conversation.")
        case .busy:
            localizedString("The model is busy. Try again in a moment.")
        case .needsApproval:
            localizedString("A tool is waiting for your approval in the chat.")
        case .noReply(let reason):
            reason ?? localizedString("The model returned no response text.")
        }
    }
}

/// Whether the message sent for a spoken turn has been answered.
private final class SendingState {
    var isDone = false
}

extension VoiceConversationIO {
    private static let speechID = "voice-conversation"

    /// Speaks into the open chat: every turn is saved like a typed one.
    static func live(coordinator: AppCoordinator, locale: Locale) -> VoiceConversationIO {
        VoiceConversationIO(
            prepare: {
                let chat = coordinator.chatViewModel
                if let model = coordinator.modelLibrary.selectedModel, chat.loadedModelID != model.id {
                    await coordinator.useModel(model)
                }
                guard chat.loadedModelID != nil else { throw VoiceConversationError.noModel }
            },
            listen: {
                let input = coordinator.speechInput
                try await input.startListening(locale: locale, endsOnSilence: true) { _, _ in }
                while input.state != .idle {
                    try await Task.sleep(for: .milliseconds(100))
                }
                // A recognizer failure is shown with its reason, not as a silent turn.
                if input.transcript.isEmpty, let error = input.lastError { throw error }
                return input.transcript
            },
            reply: { words, onText in
                let chat = coordinator.chatViewModel
                guard chat.loadedModelID != nil else { throw VoiceConversationError.noModel }
                guard !chat.isBusy else { throw VoiceConversationError.busy }
                let previous = chat.messages.last?.id
                // Ending the voice conversation must not cancel a reply that is being written.
                let sending = SendingState()
                Task {
                    chat.repliesAreSpoken = true
                    await chat.send(words, settings: coordinator.generationSettings.settings)
                    chat.repliesAreSpoken = false
                    sending.isDone = true
                }
                while !sending.isDone {
                    try await Task.sleep(for: .milliseconds(200))
                    if let last = chat.messages.last, last.id != previous, last.role == .assistant {
                        onText(last.content)
                    }
                }
                guard chat.pendingMCPApproval == nil else { throw VoiceConversationError.needsApproval }
                guard let reply = chat.messages.last, reply.id != previous,
                      reply.role == .assistant, !reply.content.isEmpty else {
                    throw VoiceConversationError.noReply(chat.errorMessage)
                }
                return reply.content
            },
            speak: { text in
                let speech = ResponseSpeechCoordinator.shared
                speech.startSpeaking(id: speechID, markdownText: text, locale: locale)
                while speech.activeMessageID == speechID, !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(150))
                }
            },
            silence: {
                coordinator.speechInput.cancelListening()
                ResponseSpeechCoordinator.shared.stop()
            },
            // Installed voices share the GPU with the model, so they wait for the whole reply.
            speaksWhileWriting: { VoiceModelStore.shared.selectedModel(of: .voice) == nil }
        )
    }
}
