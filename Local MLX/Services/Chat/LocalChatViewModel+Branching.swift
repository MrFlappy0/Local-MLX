import Foundation

extension LocalChatViewModel {
    /// Copies the conversation up to a reply into a new chat and opens it. The original is left as it is.
    func branchConversation(through messageID: UUID) async {
        guard !isBusy, !isPrivateChat, let index = messages.firstIndex(where: { $0.id == messageID }) else { return }
        let branchMessages = Array(messages[...index])
        guard await saveCurrentConversationIfNeeded(isFinalSave: true) else { return }

        do {
            let original = try await conversationStore.readConversation(id: conversationID)
            let title = original?.title ?? LocalConversation.suggestedTitle(from: branchMessages)
            let branch = LocalConversation(
                title: localizedString("\(title) (branch)"),
                modelID: original?.modelID,
                modelName: original?.modelName,
                systemInstruction: original?.systemInstruction,
                projectName: original?.projectName,
                activeSkillIDs: original?.activeSkillIDs,
                messages: branchMessages
            )
            let saved = try await conversationStore.save(branch)
            await onConversationSaved?(saved)
            await refreshRecentConversations()
            await openConversation(saved)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
