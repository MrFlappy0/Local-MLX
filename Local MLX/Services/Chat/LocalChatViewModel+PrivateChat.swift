import Foundation

extension LocalChatViewModel {
    /// Leaves the open chat, which is saved as usual, and starts one that is never stored.
    func startPrivateChat() async {
        await newConversation()
        guard messages.isEmpty, !isBusy else { return }
        isPrivateChat = true
        currentConversationTitle = localizedString("Private Chat")
    }

    /// Discards the private chat: nothing of it was written anywhere.
    func endPrivateChat() async {
        guard isPrivateChat else { return }
        await newConversation()
    }
}
