import Foundation
import FoundationModels
import Testing
@testable import Local_MLX

@Suite("Apple model")
@MainActor
struct AppleModelTests {
    @Test("history keeps the model prompt and drops empty replies")
    func historyBecomesTurns() {
        let history = [
            ChatMessage(id: UUID(), role: .user, content: "Summarize", modelPrompt: "Excerpt\nSummarize"),
            ChatMessage(id: UUID(), role: .assistant, content: ""),
            ChatMessage(id: UUID(), role: .assistant, content: "Done")
        ]
        let conversation = AppleModelConversation(history: history, instructions: "  Be brief. \n")

        #expect(conversation.instructions == "Be brief.")
        #expect(conversation.turns == [
            AppleModelTurn(role: .user, text: "Excerpt\nSummarize"),
            AppleModelTurn(role: .assistant, text: "Done")
        ])
        #expect(conversation.transcript.count == 3)
    }

    @Test("blank instructions are not sent")
    func blankInstructions() {
        let conversation = AppleModelConversation(instructions: "  \n")
        #expect(conversation.instructions == nil)
        #expect(conversation.transcript.isEmpty)
    }

    @Test("cumulative snapshots become deltas, including combining characters")
    func deltas() {
        #expect(AppleModelConversation.delta(from: "", to: "Hel") == "Hel")
        #expect(AppleModelConversation.delta(from: "Hel", to: "Hello") == "lo")
        #expect(AppleModelConversation.delta(from: "e", to: "e\u{301}") == "\u{301}")
        #expect(AppleModelConversation.delta(from: "abc", to: "xyz").isEmpty)
    }

    @Test("settings map to generation options")
    func options() {
        let greedy = AppleModelConversation.options(for: GenerationSettings(temperature: 0, maxOutputTokens: 256))
        #expect(greedy.samplingMode == .greedy)
        #expect(greedy.maximumResponseTokens == 256)
    }

    @Test("every unavailable state explains itself")
    func reasons() {
        #expect(AppleModelAvailability.available.reason == nil)
        for state in [AppleModelAvailability.deviceNotEligible, .intelligenceNotEnabled, .modelNotReady, .unavailable] {
            #expect(state.reason?.isEmpty == false)
        }
    }

    @Test("the built-in model is recognised by its identifier")
    func identity() {
        #expect(LocalModel.appleIntelligence.isAppleSystemModel)
        #expect(LocalModel.appleIntelligence.kind == .text)
        #expect(!LocalModel(id: UUID(), name: "Apple Intelligence", directoryName: "x", importedAt: .now).isAppleSystemModel)
    }
}
