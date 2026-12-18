import Testing
@testable import Local_MLX

@Suite("Chat toolbar rules")
@MainActor
struct ChatToolbarRulesTests {
    @Test("starts a new conversation only when the current one has messages")
    func newConversationRequiresMessages() {
        #expect(ChatToolbarRules.canStartNewConversation(messageCount: 0, isBusy: false) == false)
        #expect(ChatToolbarRules.canStartNewConversation(messageCount: 1, isBusy: false))
    }

    @Test("blocks a new conversation while the engine is busy")
    func newConversationBlockedWhileBusy() {
        #expect(ChatToolbarRules.canStartNewConversation(messageCount: 4, isBusy: true) == false)
        #expect(ChatToolbarRules.canStartNewConversation(messageCount: 0, isBusy: true) == false)
    }
}

@Suite("Theme motion rules")
@MainActor
struct ThemeMotionRulesTests {
    @Test("disables animation when Reduce Motion is on and keeps it otherwise")
    func reduceMotionDisablesAnimation() {
        #expect(LocalMLXTheme.Motion.resolved(LocalMLXTheme.Motion.standard, reduceMotion: true) == nil)
        #expect(LocalMLXTheme.Motion.resolved(LocalMLXTheme.Motion.standard, reduceMotion: false) != nil)
    }
}
