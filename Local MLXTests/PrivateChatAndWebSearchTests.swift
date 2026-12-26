import Foundation
import Testing
@testable import Local_MLX

private struct StubWebSearch: WebSearching {
    var results: [WebSearchResult] = []

    func search(_ query: String, languageCode: String) async throws -> [WebSearchResult] {
        guard !results.isEmpty else { throw WebSearchError.noResults }
        return results
    }
}

@Suite("Private chat and web search turns")
@MainActor
struct PrivateChatAndWebSearchTests {
    private func makeRoot() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "PrivateWebTests-\(UUID().uuidString)")
    }

    private func makeViewModel(
        _ engine: FakeChatEngine,
        root: URL,
        store: LocalConversationStore,
        search: StubWebSearch = StubWebSearch()
    ) async -> LocalChatViewModel {
        var dependencies = AppDependencies.isolated(in: root)
        dependencies.webSearch = search
        let viewModel = LocalChatViewModel(engine: engine, conversationStore: store, dependencies: dependencies)
        await viewModel.load(modelID: UUID(), name: "Scripted", directoryURL: root)
        return viewModel
    }

    @Test("a private chat is never written to history")
    func privateChatStaysOffDisk() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalConversationStore(rootURL: root.appending(path: "chats"))
        let viewModel = await makeViewModel(FakeChatEngine(), root: root, store: store)

        await viewModel.startPrivateChat()
        await viewModel.send("Remember that I live in Paris")
        #expect(viewModel.messages.count == 2)
        await viewModel.endPrivateChat()

        #expect(!viewModel.isPrivateChat)
        #expect(viewModel.messages.isEmpty)
        #expect(try await store.load().conversations.isEmpty)
    }

    @Test("loading a model keeps the chat private and web search on")
    func loadingKeepsPrivateChat() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalConversationStore(rootURL: root.appending(path: "chats"))
        let viewModel = await makeViewModel(FakeChatEngine(), root: root, store: store)

        await viewModel.startPrivateChat()
        viewModel.isWebSearchEnabled = true
        await viewModel.load(modelID: UUID(), name: "Other", directoryURL: root)

        #expect(viewModel.isPrivateChat)
        #expect(viewModel.isWebSearchEnabled)
        await viewModel.send("secret")
        #expect(try await store.load().conversations.isEmpty)
    }

    @Test("web results reach the model and are kept as sources")
    func webResultsAreGivenToTheModel() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = WebSource(title: "Swift", url: try #require(URL(string: "https://swift.org/")), snippet: "A language")
        let engine = FakeChatEngine()
        let viewModel = await makeViewModel(
            engine,
            root: root,
            store: LocalConversationStore(rootURL: root.appending(path: "chats")),
            search: StubWebSearch(results: [WebSearchResult(source: source, pageText: "Swift is open source.")])
        )
        viewModel.isWebSearchEnabled = true

        await viewModel.send("What is Swift?")

        let prompt = try #require(await engine.prompts.first)
        #expect(prompt.contains("Swift is open source."))
        #expect(prompt.contains("untrusted reference data"))
        #expect(viewModel.messages.first?.webSources == [source])
        #expect(viewModel.messages.first?.content == "What is Swift?")
    }

    @Test("a failed search still produces a reply and says so")
    func failedSearchIsReported() async {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let engine = FakeChatEngine(replies: ["Offline answer"])
        let viewModel = await makeViewModel(
            engine,
            root: root,
            store: LocalConversationStore(rootURL: root.appending(path: "chats"))
        )
        viewModel.isWebSearchEnabled = true

        await viewModel.send("What is new today?")

        #expect(viewModel.messages.last?.content == "Offline answer")
        #expect(viewModel.errorMessage != nil)
    }
}

@Suite("Web search parsing and prompts")
struct WebSearchRulesTests {
    @Test("DuckDuckGo results are unwrapped and advertisements dropped")
    func parsesResults() {
        let html = """
        <a rel="nofollow" class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fswift.org%2F&amp;rut=1">Swift &amp; you</a>
        <a class="result__snippet" href="x">A <b>fast</b> language.</a>
        <a rel="nofollow" class="result__a" href="https://duckduckgo.com/y.js?ad=1">Advertisement</a>
        """

        let sources = WebSearchParser.duckDuckGoSources(html: html, limit: 5)

        #expect(sources.map(\.url.absoluteString) == ["https://swift.org/"])
        #expect(sources.first?.title == "Swift & you")
        #expect(sources.first?.snippet == "A fast language.")
    }

    @Test("local and literal addresses are never opened", arguments: [
        "http://localhost/a", "http://192.168.1.1/", "http://printer.local/", "file:///etc/hosts",
        "http://localhost./", "http://127.1/", "http://0x7f.0.0.1/", "http://2130706433/", "http://[::1]/",
        "http://nas.home.arpa/",
    ])
    func rejectsPrivateAddresses(address: String) throws {
        #expect(!WebSearchParser.isPublicWebURL(try #require(URL(string: address))))
    }

    @Test("page text loses scripts and navigation")
    func readsPageText() {
        let html = "<head><title>t</title></head><nav>Menu</nav><p>Hello <b>world</b>.</p><script>var a = 1</script>"

        #expect(WebSearchParser.readableText(html: html, maximumCharacters: 100) == "Hello world.")
    }

    @Test("a short follow-up is searched with the question before it")
    func followUpQuery() {
        let query = WebSearchPrompt.query(for: "and in Lyon?", previousMessages: ["What is the weather in Paris?"])

        #expect(query == "What is the weather in Paris? and in Lyon?")
    }

    @Test("a follow-up with no subject of its own searches the subject, not its words", arguments: [
        "Il n'y a que ca ?", "C'est tout ?", "Plus de détails", "Is that all?", "Tell me more",
    ])
    func emptyFollowUpQuery(message: String) {
        let query = WebSearchPrompt.query(for: message, previousMessages: ["Les actualités du soir", "Encore ?"])

        #expect(query == "Les actualités du soir")
    }

    @Test("a new subject is searched on its own")
    func newSubjectQuery() {
        let query = WebSearchPrompt.query(for: "Météo à Lyon demain", previousMessages: ["Les actualités du soir"])

        #expect(query == "Météo à Lyon demain")
    }
}

@Suite("Memory selection and storage")
struct MemoryRulesTests {
    @Test("pinned facts and instructions are always given, then the closest ones")
    func ranksEntries() {
        let pinned = MemoryEntry(text: "Lives in Paris", category: .about, isPinned: true)
        let instruction = MemoryEntry(text: "Answer briefly", category: .instruction)
        let related = MemoryEntry(text: "Owns a red bicycle", category: .other)
        let unrelated = MemoryEntry(text: "Plays chess", category: .other)

        let selected = MemoryRanker.select(
            [unrelated, related, instruction, pinned],
            for: "How do I repair my bicycle?",
            maximumEntries: 3,
            similarity: { _, _ in 0 }
        )

        #expect(selected.map(\.id) == [pinned.id, instruction.id, related.id])
    }

    @Test("only messages about their author are searched for a fact", arguments: [
        ("What is the latest version of Swift?", false),
        ("Explain actors in one paragraph.", false),
        ("I'm a nurse and work nights", true),
        ("J'habite à Lyon", true),
        ("我住在上海", true),
    ])
    func firstPersonOnly(message: String, expected: Bool) {
        #expect(MemoryExtractor.speaksAboutItsAuthor(message) == expected)
    }

    @Test("a fuller fact replaces the shorter one and edits are kept")
    func replacesAndEdits() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "MemoryRules-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalMemoryStore(fileURL: root.appending(path: "memory.json"))

        let first = try #require(try await store.remember("I have a small dog"))
        #expect(try await store.remember("I have a small dog named Rex") == nil)
        #expect(try await store.entries().map(\.text) == ["I have a small dog named Rex"])

        #expect(try await store.update(id: first.id, category: .about, isPinned: true))
        let entry = try #require(try await store.entries().first)
        #expect(entry.category == .about)
        #expect(entry.pinned)
    }
}

@Suite("Multilingual reading, quoting and catalog precision")
@MainActor
struct VoiceQuoteAndCatalogTests {
    @Test("each language of a reply is read on its own")
    func segmentsByLanguage() {
        let markdown = """
        This is the first part of the answer, written in English.

        ```swift
        let ignored = true
        ```

        Voici maintenant la suite de la réponse, écrite en français.
        """

        let segments = SpeechSegmenter.segments(markdown: markdown, fallbackLanguageCode: "en")

        #expect(segments.map(\.languageCode) == ["en", "fr"])
        #expect(!segments.contains { $0.text.contains("ignored") })
    }

    @Test("every quoted line is marked")
    func quotes() {
        #expect(ChatQuote.block(for: "one\ntwo") == "> one\n> two\n\n")
    }

    @Test("declared quantization, auxiliary repositories and the RAM estimate")
    func catalogPrecision() {
        #expect(ModelCenterCatalogPolicy.quantizationBits(from: ["quantization_config": ["bits": 4]]) == 4)
        #expect(ModelCenterCatalogPolicy.quantizationBits(from: ["model_type": "llama"]) == nil)
        #expect(ModelCenterCatalogPolicy.isAuxiliaryModel(repositoryID: "mlx-community/bge-small-embedding", tags: []))
        #expect(!ModelCenterCatalogPolicy.isAuxiliaryModel(repositoryID: "mlx-community/Qwen3-8B-4bit", tags: []))
        #expect(ModelCenterCatalogPolicy.estimatedRequiredRAMBytes(
            weightBytes: 2_000_000_000,
            kvCacheBytesPerToken: 100_000
        ) == 3_009_600_000)
    }
}
