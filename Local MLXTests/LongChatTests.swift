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
