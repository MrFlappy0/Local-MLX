import Foundation
import Testing
@testable import Local_MLX

@Suite("Search providers and page reading")
struct WebSearchProviderTests {
    @Test("HTTPS is required outside the local network", arguments: [
        ("searx.example.org", "https://searx.example.org"),
        ("https://example.org/searx/search/", "https://example.org/searx"),
        ("http://localhost:8080", "http://localhost:8080"),
        ("http://192.168.1.20", "http://192.168.1.20"),
        ("http://nas.local:8888/", "http://nas.local:8888"),
    ])
    func acceptsAddresses(address: String, expected: String) {
        #expect(WebSearchConfiguration.searxngURL(from: address)?.absoluteString == expected)
    }

    @Test("public HTTP, credentials and queries are refused", arguments: [
        "", "http://searx.example.org", "http://8.8.8.8", "https://user:pass@example.org",
        "https://example.org?key=1", "ftp://example.org",
    ])
    func refusesAddresses(address: String) {
        #expect(WebSearchConfiguration.searxngURL(from: address) == nil)
    }

    @Test("each provider gets its own request, with the key only in a header")
    func buildsRequests() throws {
        var configuration = WebSearchConfiguration(provider: .searxng, address: "searx.example.org")
        let searx = try configuration.request(for: "a b", languageCode: "fr", limit: 5)
        #expect(searx.url?.absoluteString == "https://searx.example.org/search?q=a%20b&format=json&language=fr")

        configuration = WebSearchConfiguration(provider: .brave, apiKey: "secret")
        let brave = try configuration.request(for: "swift", languageCode: "ja", limit: 5)
        #expect(brave.value(forHTTPHeaderField: "X-Subscription-Token") == "secret")
        #expect(brave.url?.host() == "api.search.brave.com")
        #expect(brave.url?.absoluteString.contains("secret") == false)
        #expect(brave.url?.absoluteString.contains("search_lang") == false)

        configuration = WebSearchConfiguration(provider: .tavily, apiKey: "secret")
        let tavily = try configuration.request(for: "swift", languageCode: "en", limit: 5)
        #expect(tavily.httpMethod == "POST")
        #expect(tavily.value(forHTTPHeaderField: "Authorization") == "Bearer secret")

        #expect(throws: WebSearchError.self) {
            try WebSearchConfiguration(provider: .brave).request(for: "swift", languageCode: "en", limit: 5)
        }
    }

    @Test("provider answers become sources, public pages only")
    func parsesAnswers() {
        let searx = Data(#"""
        {"results":[{"url":"https://swift.org/","title":"Swift","content":"A <b>language</b>"},
        {"url":"http://127.0.0.1/admin","title":"Local"},{"url":"https://swift.org/","title":"Again"}]}
        """#.utf8)
        let sources = WebSearchParser.providerSources(json: searx, provider: .searxng, limit: 5)
        #expect(sources.map(\.title) == ["Swift"])
        #expect(sources.first?.snippet == "A language")

        let brave = Data(#"{"web":{"results":[{"url":"https://swift.org/","title":"Swift","description":"D"}]}}"#.utf8)
        #expect(WebSearchParser.providerSources(json: brave, provider: .brave, limit: 5).first?.snippet == "D")
        #expect(WebSearchParser.providerSources(json: Data("nope".utf8), provider: .tavily, limit: 5).isEmpty)
    }

    @Test("a page cut for length is not reported as read in full")
    func tellsCutPages() {
        let html = "<p>" + String(repeating: "word ", count: 100) + "</p>"
        #expect(WebSearchClient.readable((html, false), maximumCharacters: 100).isCut)
        #expect(!WebSearchClient.readable((html, false), maximumCharacters: 1_000).isCut)
        #expect(WebSearchClient.readable((html, true), maximumCharacters: 1_000).isCut)
    }

    @Test("sources describe what the prompt really contains")
    func sourcesFollowThePrompt() throws {
        let results = try (1...3).map { index in
            WebSearchResult(
                source: WebSource(
                    title: "Page \(index)",
                    url: try #require(URL(string: "https://example.org/\(index)")),
                    snippet: "s",
                    reading: .page
                ),
                pageText: String(repeating: "a", count: 6_000)
            )
        }

        let given = WebSearchPrompt.sources(given: results)

        #expect(given.map(\.reading) == [.page, .partialPage])
    }

    @Test("chats saved before the reading state still open")
    func decodesOlderSources() throws {
        let data = Data(#"{"title":"T","url":"https://example.org/","snippet":"s"}"#.utf8)
        #expect(try JSONDecoder().decode(WebSource.self, from: data).reading == nil)
    }
}

@Suite("Web search decided by the model")
@MainActor
struct AutomaticWebSearchTests {
    private struct Search: WebSearching {
        func search(_ query: String, languageCode: String) async throws -> [WebSearchResult] {
            let source = WebSource(title: query, url: URL(string: "https://swift.org/")!, snippet: "s", reading: .page)
            return [WebSearchResult(source: source, pageText: "Swift 6 is out.")]
        }
    }

    private static let call = #"<tool_call>{"name":"web_search","arguments":{"query":"swift release"}}</tool_call>"#

    private func makeViewModel(_ engine: FakeChatEngine, root: URL, isAllowed: Bool) async -> LocalChatViewModel {
        var dependencies = AppDependencies.isolated(in: root)
        dependencies.webSearch = Search()
        dependencies.automaticWebSearch = { isAllowed }
        let viewModel = LocalChatViewModel(
            engine: engine,
            conversationStore: LocalConversationStore(rootURL: root.appending(path: "chats")),
            dependencies: dependencies
        )
        await viewModel.load(modelID: UUID(), name: "Scripted", directoryURL: root)
        return viewModel
    }

    @Test("choosing the loaded model again reloads only when its draft changed")
    func reloadsForANewDraft() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "Reload-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let engine = FakeChatEngine()
        let viewModel = await makeViewModel(engine, root: root, isAllowed: false)
        let modelID = try #require(viewModel.loadedModelID)

        await viewModel.load(modelID: modelID, name: "Scripted", directoryURL: root)
        #expect(await engine.loadCount == 1)

        await viewModel.load(modelID: modelID, name: "Scripted", directoryURL: root, draftModelURL: root)
        #expect(await engine.loadCount == 2)
    }

    @Test("the model searches once and answers from the results")
    func searchesWhenAsked() async {
        let root = FileManager.default.temporaryDirectory.appending(path: "AutoWeb-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        // It asks again after reading the results, which must not start another search.
        let engine = FakeChatEngine(replies: [Self.call, "Swift 6 [1]. " + Self.call])
        let viewModel = await makeViewModel(engine, root: root, isAllowed: true)

        await viewModel.send("What is the latest Swift?")

        #expect(await engine.prompts.count == 2)
        #expect(await engine.prompts.last?.contains("Swift 6 is out.") == true)
        #expect(viewModel.messages.first?.webQuery == "swift release")
        #expect(viewModel.messages.first?.webSources?.count == 1)
        #expect(viewModel.messages.last?.content == "Swift 6 [1].")
    }

    @Test("without the permission nothing leaves the device")
    func staysOfflineUnlessAllowed() async {
        let root = FileManager.default.temporaryDirectory.appending(path: "AutoWeb-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let engine = FakeChatEngine(replies: [Self.call])
        let viewModel = await makeViewModel(engine, root: root, isAllowed: false)

        await viewModel.send("What is the latest Swift?")

        #expect(await engine.prompts.count == 1)
        #expect(viewModel.messages.first?.webSources == nil)
    }
}
