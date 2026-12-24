import Foundation
import SwiftUI

/// Sending, editing, attachments, feedback and model loading.
extension ChatView {
    /// The "stopping" state lasts until generation really ends, not just until the stop call returns.
    func stopGenerationAction() {
        guard viewModel.isGenerating, !isStoppingGeneration else { return }
        isStoppingGeneration = true
        Task {
            await viewModel.stopGeneration()
        }
    }

    func applyWorkspaceSelection(attachments: [DocumentAttachment], query: String) {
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

    func sendDraftMessage(for model: LocalModel?) {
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

    func importDocuments(from urls: [URL]) {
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

    func beginEditing(_ message: ChatMessage) {
        draftMessage = message.content
        selectedAttachments = message.attachments ?? []
        editingMessageID = message.id
        composerFocusTrigger += 1
    }

    func cancelEditing() {
        draftMessage = ""
        selectedAttachments = []
        editingMessageID = nil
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
