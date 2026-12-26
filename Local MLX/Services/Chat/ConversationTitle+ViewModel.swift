import Foundation

extension LocalChatViewModel {
    /// Names a conversation after its first reply. It works from the stored copy, so the user can
    /// switch, rename or delete the chat while the title is being generated.
    func applyAutomaticTitle(
        to id: UUID,
        using provider: ConversationTitleGenerator.Provider = ConversationTitleGenerator.title
    ) async {
        guard let conversation = try? await conversationStore.readConversation(id: id),
              conversation.hasPlaceholderTitle
        else { return }
        let replies = conversation.messages.filter { $0.role == .assistant }
        guard replies.count == 1,
              let response = replies.first?.content, !response.isEmpty,
              let prompt = conversation.messages.first(where: { $0.role == .user })?.content,
              let title = await provider(prompt, response)
        else { return }

        do {
            guard try await conversationStore.applyGeneratedTitle(title, id: id) != nil,
                  // Read again: the chat may have been deleted meanwhile and must not be synced back.
                  let stored = try await conversationStore.readConversation(id: id)
            else { return }
            if conversationID == id {
                currentConversationTitle = stored.title
            }
            // Replace only: inserting could bring a deleted chat back into the list.
            if let index = recentConversations.firstIndex(where: { $0.id == id }) {
                recentConversations[index] = ConversationSummary(stored)
                recentConversations.sort { $0.updatedAt > $1.updatedAt }
            }
            publishWidgetSnapshot()
            if let onConversationSaved {
                await onConversationSaved(stored)
            }
        } catch {
            // A title is optional: keep the placeholder and do not interrupt the chat.
            StoreDiagnostics.recordFailure(error, during: "Saving a generated conversation title")
        }
    }
}
