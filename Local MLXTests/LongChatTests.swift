import Foundation
import Testing
@testable import Local_MLX

@Suite("Streaming Markdown")
struct IncrementalMarkdownTests {
    private let document = """
    # Title

    First paragraph.

    Second paragraph
    on two lines.

    - one
    - two
      ```
      inside an item

      still going
      ```

    > quoted

    ```swift
    let a = 1

    let b = 2
    ```

    $$
    x = 1

    y = 2
    $$

    | A | B |
    |---|---|
    | 1 | 2 |

    ---

    Last words.
    """

    @Test("parsing a growing reply gives what parsing it whole gives", arguments: [1, 7, 40, 10_000])
    func matchesFullParse(chunk: Int) {
        var parser = IncrementalMarkdownParser()
        var end = document.startIndex
        while end < document.endIndex {
            end = document.index(end, offsetBy: chunk, limitedBy: document.endIndex) ?? document.endIndex
            let prefix = String(document[..<end])
            #expect(parser.blocks(for: prefix) == MarkdownBlockParser.parse(prefix))
        }
    }

    @Test("another reply in the same view starts over")
    func startsOver() {
        var parser = IncrementalMarkdownParser()
        _ = parser.blocks(for: "One.\n\nTwo.\n\nThree")

        #expect(parser.blocks(for: "Other") == MarkdownBlockParser.parse("Other"))
    }
}

@Suite("History list")
struct ConversationListTests {
    private func makeStore() -> (LocalConversationStore, URL) {
        let root = FileManager.default.temporaryDirectory.appending(path: "ConversationList-\(UUID().uuidString)")
        return (LocalConversationStore(rootURL: root), root)
    }

    @Test("lists carry a short preview, not the transcript")
    func summarizes() async throws {
        let (store, root) = makeStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let long = String(repeating: "word ", count: 500)
        let saved = try await store.save(LocalConversation(messages: [
            ChatMessage(id: UUID(), role: .user, content: "Question"),
            ChatMessage(id: UUID(), role: .assistant, content: long),
        ]))

        let summary = try #require(try await store.list().conversations.first)

        #expect(summary.id == saved.id)
        #expect(summary.preview.count == 300)
    }

    @Test("search ignores case and accents and follows later changes")
    func searches() async throws {
        let (store, root) = makeStore()
        defer { try? FileManager.default.removeItem(at: root) }
        var chat = try await store.save(LocalConversation(messages: [
            ChatMessage(id: UUID(), role: .user, content: "Une Réunion à Zürich"),
        ]))

        #expect(try await store.search("reunion ZURICH").conversations.map(\.id) == [chat.id])
        #expect(try await store.search("geneve").conversations.isEmpty)

        chat.messages.append(ChatMessage(id: UUID(), role: .assistant, content: "Genève aussi"))
        _ = try await store.save(chat)

        #expect(try await store.search("geneve").conversations.map(\.id) == [chat.id])
    }
}

@Suite("Long chat compaction")
struct ContextCompactionTests {
    private func history(exchanges: Int, length: Int) -> [ChatMessage] {
        (0..<exchanges).flatMap { index in [
            ChatMessage(id: UUID(), role: .user, content: "Q\(index) " + String(repeating: "a", count: length)),
            ChatMessage(id: UUID(), role: .assistant, content: "A\(index) " + String(repeating: "b", count: length)),
        ] }
    }

    @Test("a chat that fits is left alone")
    func keepsShortChats() {
        #expect(ContextCompaction.cut(history(exchanges: 3, length: 100), fixedTokens: 50, budget: 4_000) == nil)
    }

    @Test("the recent part starts with a question and always holds the last exchange")
    func cutsOnQuestions() throws {
        let long = history(exchanges: 10, length: 900)
        let cut = try #require(ContextCompaction.cut(long, fixedTokens: 0, budget: 2_000))

        #expect(cut > 0)
        #expect(cut.isMultiple(of: 2))
        #expect(ContextCompaction.cut(long, fixedTokens: 0, budget: 100) == 18)
    }

    @Test("a summary replaces what it covers until those messages change")
    func appliesSummary() {
        var messages = history(exchanges: 2, length: 1)
        let summary = ContextSummary(text: "Short", covered: messages.prefix(2).map(\.content))

        let compacted = ContextCompaction.history(messages, summary: summary)
        #expect(compacted.count == 4)
        #expect(compacted[0].content.hasSuffix("Short"))
        #expect(compacted[2].content == messages[2].content)

        messages[0].content = "edited"
        #expect(ContextCompaction.history(messages, summary: summary) == messages)
    }

    @Test("the smaller of the two limits is the window")
    func picksWindow() {
        #expect(ContextCompaction.window(maxKVSize: 4_096, modelLimit: 32_000) == 4_096)
        #expect(ContextCompaction.window(maxKVSize: nil, modelLimit: nil) == ContextCompaction.fallbackWindow)
    }

    @Test("a long chat is summarized for the model and stays whole on screen")
    @MainActor
    func compactsBeforeReplying() async {
        let root = FileManager.default.temporaryDirectory.appending(path: "Compaction-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let engine = FakeChatEngine(sideReply: "They talked about bread.")
        let viewModel = LocalChatViewModel(
            engine: engine,
            conversationStore: LocalConversationStore(rootURL: root.appending(path: "chats")),
            dependencies: .isolated(in: root)
        )
        await viewModel.load(modelID: UUID(), name: "Scripted", directoryURL: root)
        var settings = GenerationSettings.default
        settings.maxKVSize = 1_024
        let long = String(repeating: "bread ", count: 200)

        for _ in 0..<4 {
            await viewModel.send(long, settings: settings)
        }

        #expect(viewModel.messages.count == 8)
        #expect(viewModel.summarizedMessageCount > 0)
        #expect(await !engine.sidePrompts.isEmpty)
        #expect(await engine.restoredHistories.last?.first?.contains("They talked about bread.") == true)
        #expect(viewModel.errorMessage == nil)
    }
}
