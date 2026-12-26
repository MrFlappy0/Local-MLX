import Foundation
import Testing
@testable import Local_MLX

private struct LinkReader: WebSearching {
    let page: WebSearchResult

    func search(_ query: String, languageCode: String) async throws -> [WebSearchResult] {
        throw WebSearchError.noResults
    }

    func read(_ links: [URL]) async -> [WebSearchResult] {
        links == [page.source.url] ? [page] : []
    }
}

@Suite("Linked pages and addresses")
struct WebLinkTests {
    @Test("only explicit public addresses are read from a message")
    func findsLinks() {
        let links = WebSearchPrompt.links(
            in: "Compare https://swift.org/blog/ and www.example.com with main.py and http://localhost:8080/"
        )

        #expect(links.map { $0.host() } == ["swift.org", "www.example.com"])
    }

    @Test("private network addresses are recognised", arguments: [
        ([127, 0, 0, 1], true), ([10, 1, 2, 3], true), ([172, 20, 0, 1], true), ([192, 168, 1, 1], true),
        ([169, 254, 0, 1], true), ([8, 8, 8, 8], false), ([172, 32, 0, 1], false),
    ] as [([UInt8], Bool)])
    func privateIPv4(address: [UInt8], isPrivate: Bool) {
        #expect(WebAddressPolicy.isPrivate(address) == isPrivate)
    }

    @Test("private IPv6 addresses are recognised")
    func privateIPv6() {
        let loopback: [UInt8] = Array(repeating: 0, count: 15) + [1]
        let linkLocal: [UInt8] = [0xfe, 0x80] + Array(repeating: 0, count: 14)
        let mapped: [UInt8] = Array(repeating: 0, count: 10) + [0xff, 0xff, 192, 168, 0, 1]
        let public6: [UInt8] = [0x26, 0x06, 0x47, 0x00] + Array(repeating: 0, count: 11) + [1]

        #expect(WebAddressPolicy.isPrivate(loopback))
        #expect(WebAddressPolicy.isPrivate(linkLocal))
        #expect(WebAddressPolicy.isPrivate(mapped))
        #expect(!WebAddressPolicy.isPrivate(public6))
    }

    @Test("the main part of a page is preferred to its menus")
    func readsMainContent() {
        let body = String(repeating: "Useful sentence. ", count: 20)
        let html = "<body><div>Cookie menu</div><main><p>\(body)</p></main><div>Related links</div></body>"

        let text = WebSearchParser.readableText(html: html, maximumCharacters: 1_000)

        #expect(text.hasPrefix("Useful sentence."))
        #expect(!text.contains("Cookie"))
        #expect(!text.contains("Related"))
    }

    @Test("a page is decoded with the character set it declares")
    func decodesOlderPages() {
        let data = Data([0x63, 0x61, 0x66, 0xE9])

        #expect(WebSearchParser.decode(data, charset: "iso-8859-1") == "café")
    }

    @Test("a linked page is read instead of searching")
    @MainActor
    func linkedPageReachesTheModel() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "WebLinkTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try #require(URL(string: "https://swift.org/blog/"))
        let source = WebSource(title: "Blog", url: url, snippet: "News")
        var dependencies = AppDependencies.isolated(in: root)
        dependencies.webSearch = LinkReader(page: WebSearchResult(source: source, pageText: "Linked page text."))
        let engine = FakeChatEngine()
        let viewModel = LocalChatViewModel(
            engine: engine,
            conversationStore: LocalConversationStore(rootURL: root.appending(path: "chats")),
            dependencies: dependencies
        )
        await viewModel.load(modelID: UUID(), name: "Scripted", directoryURL: root)
        viewModel.isWebSearchEnabled = true

        await viewModel.send("Summarize https://swift.org/blog/")

        #expect(try #require(await engine.prompts.first).contains("Linked page text."))
        #expect(viewModel.messages.first?.webSources == [source])
        #expect(viewModel.errorMessage == nil)
    }
}

@Suite("Tools of several MCP servers")
struct MCPToolNamingTests {
    private func tool(_ name: String, server: UUID, serverName: String) -> LocalMCPToolDescriptor {
        LocalMCPToolDescriptor(
            serverID: server,
            serverName: serverName,
            name: name,
            description: "",
            requiresExplicitConfirmation: true
        )
    }

    @Test("two servers with the same tool name are told apart")
    func distinguishesSameNames() throws {
        let first = UUID()
        let second = UUID()
        let tools = LocalMCPToolDescriptor.distinguished([
            tool("search", server: first, serverName: "Web Search"),
            tool("search", server: second, serverName: "arXiv"),
            tool("fetch", server: second, serverName: "arXiv"),
        ])

        #expect(tools.map(\.callName) == ["web_search.search", "arxiv.search", "fetch"])
        let call = try #require(LocalToolCallParser.parseMCPCall(
            #"<tool_call>{"name":"mcp:arxiv.search","arguments":{}}</tool_call>"#,
            availableTools: tools
        ))
        #expect(call.serverID == second)
        #expect(call.toolName == "search")
    }

    @Test("a server with many tools does not hide the others")
    func listsEveryServer() {
        let large = UUID()
        let small = UUID()
        let tools = (0..<40).map { tool("tool\($0)", server: large, serverName: "Large") }
            + [tool("only", server: small, serverName: "Small")]

        let listed = LocalToolCallParser.listed(tools)

        #expect(listed.count == LocalToolCallParser.maximumListedTools)
        #expect(listed.contains { $0.serverID == small })
    }

    @Test("the folders of Node and uv are searched after the system ones")
    func completesTheSearchPath() {
        let path = LocalMCPCommandPolicy.searchPath(inherited: "/usr/bin:/bin", home: "/Users/someone")
            .split(separator: ":").map(String.init)

        #expect(path.first == "/usr/bin")
        #expect(path.contains("/opt/homebrew/bin"))
        #expect(path.contains("/Users/someone/.local/bin"))
        #expect(path.count == Set(path).count)
    }

    @Test("a further page of tools is asked for")
    func readsTheNextCursor() {
        let paged = Data(#"{"result":{"tools":[],"nextCursor":"2"}}"#.utf8)
        let last = Data(#"{"result":{"tools":[]}}"#.utf8)

        #expect(LocalMCPJSONRPCCodec.nextCursor(in: paged) == "2")
        #expect(LocalMCPJSONRPCCodec.nextCursor(in: last) == nil)
    }
}

@Suite("Search indexes")
struct SearchIndexTests {
    @Test("words match without accents or plural, and Chinese is split")
    func tokenizes() {
        #expect(LocalDocumentWorkspaceStore.tokens(in: "Les Résumés") == ["les", "resume"])
        #expect(LocalDocumentWorkspaceStore.tokens(in: "contracts") == LocalDocumentWorkspaceStore.tokens(in: "Contract"))
        #expect(LocalDocumentWorkspaceStore.tokens(in: "我们喜欢读书").count > 1)
    }

    @Test("history finds words in any order and sees files changed outside")
    func searchesHistory() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "SearchIndexTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalConversationStore(rootURL: root)
        var chat = try await store.save(LocalConversation(title: "Résumé of the budget meeting"))

        #expect(try await store.search("meeting resume").conversations.map(\.id) == [chat.id])
        #expect(try await store.search("meeting holidays").conversations.isEmpty)

        chat.title = "Holidays"
        _ = try await LocalConversationStore(rootURL: root).save(chat)

        #expect(try await store.search("holidays").conversations.map(\.id) == [chat.id])
    }

    @Test("models on disk are listed again when the index is damaged")
    func recoversModelLibrary() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "ModelIndexTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID()
        let folder = root.appending(path: id.uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"model_type":"qwen3","_name_or_path":"org/Qwen3-4B"}"#.utf8)
            .write(to: folder.appending(path: "config.json"))
        try Data().write(to: folder.appending(path: "model.safetensors"))
        try Data("{damaged".utf8).write(to: root.appending(path: "library.json"))

        let snapshot = try await ModelLibraryRepository(rootURL: root).load()

        #expect(snapshot.models.map(\.id) == [id])
        #expect(snapshot.models.first?.name == "Qwen3-4B")
        #expect(snapshot.selectedModelID == id)
    }
}
