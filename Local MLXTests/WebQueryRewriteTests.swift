import Foundation
import Testing
@testable import Local_MLX

@Suite("Search words written by a model")
struct WebQueryRewriteRulesTests {
    @Test("reasoning and quotes are removed", arguments: [
        ("weather Lyon tomorrow", "weather Lyon tomorrow"),
        ("  \"weather Lyon\"\n", "weather Lyon"),
        ("« météo à Lyon »", "météo à Lyon"),
        ("“\"東京 天気\"”", "東京 天気"),
        ("<think>\nThey ask about Lyon.\n</think>\n\nweather Lyon", "weather Lyon"),
        ("They ask about Lyon.\n</think>\nweather Lyon", "weather Lyon"),
        ("\"exact phrase\" swift", "\"exact phrase\" swift"),
    ])
    func cleansReplies(reply: String, expected: String) {
        #expect(WebSearchPrompt.rewrittenQuery(from: reply) == expected)
    }

    @Test("unusable replies are refused", arguments: [
        "", "   ", "\"\"", "?!", "Sure, here it is:\nweather Lyon",
        "<think>Still thinking about it", "<|channel|>analysis", "<tool_call>{}</tool_call>",
        String(repeating: "word ", count: 60),
    ])
    func refusesReplies(reply: String) {
        #expect(WebSearchPrompt.rewrittenQuery(from: reply) == nil)
    }

    @Test("only the latest user messages are given to the model")
    func boundsThePrompt() {
        let prompt = WebSearchPrompt.rewritePrompt(
            for: "and there?",
            previousMessages: ["oldest", "two", "three", "four", "five " + String(repeating: "a", count: 2_000)]
        )

        #expect(!prompt.contains("oldest"))
        #expect(prompt.contains("- two"))
        #expect(prompt.contains("and there?"))
        #expect(prompt.count < 1_500)
    }
}

@Suite("Web search for a follow-up")
@MainActor
struct WebQueryRewriteTests {
    private struct Search: WebSearching {
        func search(_ query: String, languageCode: String) async throws -> [WebSearchResult] {
            let source = WebSource(title: query, url: URL(string: "https://example.org/")!, snippet: "s", reading: .page)
            return [WebSearchResult(source: source, pageText: "Secret page text.")]
        }
    }

    private func makeViewModel(_ engine: FakeChatEngine, root: URL) async -> LocalChatViewModel {
        var dependencies = AppDependencies.isolated(in: root)
        dependencies.webSearch = Search()
        let viewModel = LocalChatViewModel(
            engine: engine,
            conversationStore: LocalConversationStore(rootURL: root.appending(path: "chats")),
            dependencies: dependencies
        )
        await viewModel.load(modelID: UUID(), name: "Scripted", directoryURL: root)
        viewModel.isWebSearchEnabled = true
        return viewModel
    }

    @Test("a follow-up is searched with the model's words, the first message as written")
    func rewritesFollowUps() async {
        let root = FileManager.default.temporaryDirectory.appending(path: "Rewrite-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let engine = FakeChatEngine(sideReply: "\"Wetter Hamburg morgen\"")
        let viewModel = await makeViewModel(engine, root: root)

        await viewModel.send("Wie ist das Wetter in Berlin?")

        #expect(await engine.sidePrompts.isEmpty)
        #expect(viewModel.messages.first?.webQuery == "Wie ist das Wetter in Berlin?")

        await viewModel.send("Und morgen in Hamburg?")

        let sidePrompts = await engine.sidePrompts
        #expect(sidePrompts.count == 1)
        #expect(sidePrompts.first?.contains("Wie ist das Wetter in Berlin?") == true)
        // Neither the pages read for the earlier message nor the replies are given.
        #expect(sidePrompts.first?.contains("Secret page text.") == false)
        #expect(sidePrompts.first?.contains("Done") == false)
        #expect(viewModel.messages.dropFirst(2).first?.webQuery == "Wetter Hamburg morgen")
        #expect(viewModel.messages.count == 4)
        #expect(await engine.prompts.count == 2)
    }

    @Test("without usable words the messages are searched as before", arguments: [
        nil, "I cannot tell.\nSorry.",
    ] as [String?])
    func fallsBack(sideReply: String?) async {
        let root = FileManager.default.temporaryDirectory.appending(path: "Rewrite-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let engine = FakeChatEngine(sideReply: sideReply)
        let viewModel = await makeViewModel(engine, root: root)

        await viewModel.send("What is the weather in Paris?")
        await viewModel.send("and in Lyon?")

        #expect(viewModel.messages.dropFirst(2).first?.webQuery == "What is the weather in Paris? and in Lyon?")
        #expect(viewModel.messages.last?.content == "Done")
        #expect(viewModel.errorMessage == nil)
    }
}
