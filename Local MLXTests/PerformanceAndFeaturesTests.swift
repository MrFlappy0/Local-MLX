import Foundation
import Testing
@testable import Local_MLX

@Suite("Performance engine, hardware profiles, and leader features")
struct PerformanceAndFeaturesTests {
    @Test("detects M1 through M5 and iPhone A16 through A19 hardware bandwidth and adaptive limits")
    func hardwareProfilesAndAdaptiveBudgets() {
        #expect(AppleSiliconHardwareProfile.estimatedBandwidthGBPerSecond(forChipName: "Apple M5") == 153)
        #expect(AppleSiliconHardwareProfile.estimatedBandwidthGBPerSecond(forChipName: "Apple M5 Pro") == 307)
        #expect(AppleSiliconHardwareProfile.estimatedBandwidthGBPerSecond(forChipName: "Apple M5 Max") == 614)
        #expect(AppleSiliconHardwareProfile.estimatedBandwidthGBPerSecond(forChipName: "Apple M5 Ultra") == 1_228)
        #expect(AppleSiliconHardwareProfile.estimatedBandwidthGBPerSecond(forChipName: "Apple M4 Pro") == 273)

        let a19Pro = AppleSiliconHardwareProfile.estimatedProfile(forMachineIdentifier: "iPhone18,3")
        #expect(a19Pro.chipName == "Apple A19 Pro")
        #expect(a19Pro.bandwidthGBPerSecond == 75)

        let a18Pro = AppleSiliconHardwareProfile.estimatedProfile(forMachineIdentifier: "iPhone17,1")
        #expect(a18Pro.chipName == "Apple A18 Pro")
        #expect(a18Pro.bandwidthGBPerSecond == 60)

        let a17Pro = AppleSiliconHardwareProfile.estimatedProfile(forMachineIdentifier: "iPhone16,1")
        #expect(a17Pro.chipName == "Apple A17 Pro")
        #expect(a17Pro.bandwidthGBPerSecond == 51.2)

        let mac24GB = UInt64(24) * 1_024 * 1_024 * 1_024
        #expect(AppleSiliconHardwareProfile.recommendedWiredFraction(for: .maxPerformance, isMobile: false, physicalMemoryBytes: mac24GB) == 0.85)
        #expect(AppleSiliconHardwareProfile.recommendedWiredFraction(for: .balanced, isMobile: false, physicalMemoryBytes: mac24GB) == 0.75)
        #expect(AppleSiliconHardwareProfile.recommendedPrefillStepSize(for: .maxPerformance, isMobile: false, physicalMemoryBytes: mac24GB) == 2_048)
        #expect(AppleSiliconHardwareProfile.recommendedMaxKVSize(for: .balanced, isMobile: false, physicalMemoryBytes: mac24GB) == nil)

        let iphone8GB = UInt64(8) * 1_024 * 1_024 * 1_024
        let iphone6GB = UInt64(6) * 1_024 * 1_024 * 1_024
        #expect(AppleSiliconHardwareProfile.recommendedWiredFraction(for: .maxPerformance, isMobile: true, physicalMemoryBytes: iphone8GB) == 0.62)
        #expect(AppleSiliconHardwareProfile.recommendedWiredFraction(for: .maxPerformance, isMobile: true, physicalMemoryBytes: iphone6GB) == 0.50)
        #expect(AppleSiliconHardwareProfile.recommendedPrefillStepSize(for: .balanced, isMobile: true, physicalMemoryBytes: iphone8GB) == 512)
        #expect(AppleSiliconHardwareProfile.recommendedPrefillStepSize(for: .balanced, isMobile: true, physicalMemoryBytes: iphone6GB) == 256)
    }

    @Test("highlights 20k chars linearly in O(L) without dropping characters and parses headings, lists, quotes, and math")
    func linearHighlighterAndRichMarkdownBlocks() {
        let unit = "func step(_ value: Int) -> Int { return value + 42 } // comment\n"
        let largeCode = String(repeating: unit, count: 320) // ~20k characters
        let clock = ContinuousClock()
        let startedAt = clock.now
        let highlighted = MarkdownSyntaxHighlighter.highlight(largeCode, language: "swift")
        let elapsed = startedAt.duration(to: clock.now)
        #expect(String(highlighted.characters) == largeCode)
        #expect(elapsed < .seconds(2))

        let richMarkdown = """
        # Titre principal

        > Citation importante

        - Premier point
        - Deuxième point

        ---

        $$
        E = mc^2
        $$
        """
        let blocks = MarkdownBlockParser.parse(richMarkdown)
        #expect(blocks.contains(.heading(id: 0, level: 1, content: "Titre principal")))
        #expect(blocks.contains(.blockquote(id: 1, content: "Citation importante")))
        #expect(blocks.contains(.bulletList(id: 2, ordered: false, items: ["Premier point", "Deuxième point"])))
        #expect(blocks.contains(.divider(id: 3)))
        #expect(blocks.contains(.mathBlock(id: 4, latex: "E = mc^2")))
    }

    @Test("decodes legacy GenerationSettings and distinguishes gemma text from vision models")
    func generationSettingsAndGemmaClassification() throws {
        let legacyJSON = Data(#"{"temperature":0.6,"maxOutputTokens":768}"#.utf8)
        let decoded = try JSONDecoder().decode(GenerationSettings.self, from: legacyJSON)
        #expect(decoded.stopSequences.isEmpty)
        #expect(decoded.jsonModeEnabled == false)
        #expect(decoded.jsonSchema == "")

        let wired = LocalChatEngine.wiredLimitBytes(
            for: .balanced,
            recommendedMaxBytes: 16 * 1_024 * 1_024 * 1_024,
            hardwareProfile: AppleSiliconHardwareProfile(
                chipName: "Apple M5 Pro",
                memoryBandwidthGBPerSecond: 307,
                physicalMemoryBytes: 24 * 1_024 * 1_024 * 1_024,
                isMobileDevice: false
            )
        )
        #expect(wired == 12 * 1_024 * 1_024 * 1_024)

        var buffer = ""
        let firstStep = LocalChatEngine.applyStopSequences(chunk: "Hello </end", accumulated: &buffer, stopSequences: ["</end>"])
        #expect(!firstStep.didHitStop)
        let secondStep = LocalChatEngine.applyStopSequences(chunk: "> ignored", accumulated: &buffer, stopSequences: ["</end>"])
        #expect(secondStep.didHitStop)
        #expect(buffer == "Hello ")

        #expect(ModelCenterCatalogPolicy.kind(from: ["model_type": "gemma3_text", "architectures": ["Gemma3ForCausalLM"]]) == .text)
        #expect(ModelCenterCatalogPolicy.kind(from: ["model_type": "gemma4_text"]) == .text)
        #expect(ModelCenterCatalogPolicy.kind(from: ["model_type": "gemma3", "vision_config": ["image_size": 896]]) == .vision)
    }

    @Test("parses OpenAI response_format and stop sequences and cleans JSON responses")
    func apiStructuredOutputAndStopSequences() throws {
        let payload = Data("""
        {
          "model": "qwen3-4b",
          "messages": [{"role": "user", "content": "Give status"}],
          "stop": ["END", "STOP"],
          "response_format": {
            "type": "json_schema",
            "json_schema": {"name": "status", "schema": {"type": "object"}}
          }
        }
        """.utf8)
        let req = try JSONDecoder().decode(LocalAPIChatRequest.self, from: payload)
        let prepared = LocalAPIServer.prepareRequest(req)
        #expect(prepared.settings.jsonModeEnabled == true)
        #expect(prepared.settings.stopSequences == ["END", "STOP"])
        #expect(prepared.messages.first?.role == "system")
        #expect(prepared.messages.first?.content.contains("JSON Schema") == true)

        let fenced = "```json\n{\"ok\":true}\n```"
        #expect(LocalAPIServer.cleanedJSONOutput(fenced) == "{\"ok\":true}")
    }

    @Test("persists CustomPromptLibraryStore CRUD operations in temporary directory")
    func customPromptLibraryCRUD() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("PromptLib-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = CustomPromptLibraryStore(fileURL: tempDir.appendingPathComponent("prompts.json"))
        let added = try await store.add(title: "Swift Review", content: "Focus on concurrency.", category: "Code")
        #expect(added.count == 1)
        let loaded = try await store.prompts()
        #expect(loaded.first?.title == "Swift Review")

        var edited = try #require(loaded.first)
        edited.content = "Focus on Swift 6 isolation."
        let updated = try await store.update(edited)
        #expect(updated.first?.content == "Focus on Swift 6 isolation.")

        let afterDelete = try await store.delete(id: edited.id)
        #expect(afterDelete.isEmpty)
    }

    @Test("encodes and decodes LocalMCP JSON-RPC payloads and enforces localhost restriction")
    func localMCPCodecAndValidation() async throws {
        let requestData = try LocalMCPJSONRPCCodec.makeRequestData(id: 7, method: "tools/list")
        let reqJSON = try #require(try JSONSerialization.jsonObject(with: requestData) as? [String: Any])
        #expect(reqJSON["jsonrpc"] as? String == "2.0")
        #expect(reqJSON["method"] as? String == "tools/list")

        let serverID = UUID()
        let toolsPayload = Data("""
        {
          "jsonrpc": "2.0",
          "id": 7,
          "result": {
            "tools": [
              {"name": "read_file", "description": "Reads local file", "annotations": {"readOnlyHint": true}},
              {"name": "write_file", "description": "Writes file"}
            ]
          }
        }
        """.utf8)
        let tools = try LocalMCPJSONRPCCodec.parseToolsListResponse(data: toolsPayload, serverID: serverID, serverName: "FS")
        #expect(tools.count == 2)
        #expect(tools[0].requiresExplicitConfirmation == false)
        #expect(tools[1].requiresExplicitConfirmation == true)

        #expect(LocalMCPJSONRPCCodec.isLoopbackURL("http://127.0.0.1:3000/mcp"))
        #expect(LocalMCPJSONRPCCodec.isLoopbackURL("http://localhost:8080"))
        #expect(!LocalMCPJSONRPCCodec.isLoopbackURL("https://example.com/mcp"))

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("MCPStore-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let service = LocalMCPClientService(fileURL: tempDir.appendingPathComponent("mcp.json"))
        let remoteServer = LocalMCPServerConfiguration(name: "Remote", transport: .httpLocalhost, commandOrURL: "https://remote.invalid")
        await #expect(throws: LocalMCPError.nonLoopbackHostRejected) {
            try await service.saveServer(remoteServer)
        }
    }

    @Test("validates kvScheme, draftModelID persistence, MCP tool call parsing, and hybrid RAG scoring")
    func v11FeaturesAndOptimizations() throws {
        let draftID = UUID()
        let settings = GenerationSettings(kvScheme: "turbo8v3", draftModelID: draftID)
        #expect(settings.kvScheme == "turbo8v3")
        #expect(settings.draftModelID == draftID)

        let invalidScheme = GenerationSettings(kvScheme: "unknown_scheme")
        #expect(invalidScheme.kvScheme == nil)

        let encoded = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(GenerationSettings.self, from: encoded)
        #expect(decoded.kvScheme == "turbo8v3")
        #expect(decoded.draftModelID == draftID)

        let descriptor = LocalMCPToolDescriptor(
            serverID: UUID(),
            serverName: "LocalFS",
            name: "list_notes",
            description: "Lists notes",
            requiresExplicitConfirmation: true
        )
        let mcpPayload = #"<tool_call>{"name":"mcp:list_notes","arguments":{"folder":"work"}}</tool_call>"#
        let parsedMCP = try #require(LocalToolCallParser.parseMCPCall(mcpPayload, availableTools: [descriptor]))
        #expect(parsedMCP.toolName == "list_notes")
        #expect(parsedMCP.decodedArguments()["folder"] as? String == "work")
        #expect(LocalToolCallParser.parse(mcpPayload) == nil)

        let pureBM25 = LocalDocumentWorkspaceStore.hybridScore(bm25Score: 1.5, semanticSimilarity: nil)
        let boosted = LocalDocumentWorkspaceStore.hybridScore(bm25Score: 1.5, semanticSimilarity: 0.8)
        #expect(pureBM25 == 1.5)
        #expect(boosted == 3.5)
    }

    @Test("evaluates thermal states and safe idle memory pressure handling")
    func platformRuntimeResilience() async {
        #expect(!PlatformRuntimeMonitor.isConstrainedThermalState(.nominal))
        #expect(!PlatformRuntimeMonitor.isConstrainedThermalState(.fair))
        #expect(PlatformRuntimeMonitor.isConstrainedThermalState(.serious))
        #expect(PlatformRuntimeMonitor.isConstrainedThermalState(.critical))

        let engine = LocalChatEngine()
        await engine.trimCacheForBackground()
        let unloaded = await engine.handleMemoryPressure(unloadIfIdle: true)
        #expect(unloaded == true)
    }

    @Test("strips markdown for TTS, persists benchmark history, parses MCP schema, and honors iCloud tombstones")
    func auditFixesAndNewStores() async throws {
        // 1. TTS Markdown cleaning
        let speech = ResponseSpeechCoordinator.plainSpeechText(
            from: "## Title\nUse **bold** and `code` with [docs](https://example.com).\n```swift\nlet x = 1\n```"
        )
        #expect(speech == "Title Use bold and code with docs.")

        // 2. BenchmarkHistoryStore persistence
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalMLXAuditTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let benchStore = BenchmarkHistoryStore(
            customFileURL: tempRoot.appendingPathComponent("bench.json")
        )
        let sampleResult = ModelBenchmarkResult(
            modelName: "Qwen3-4B-4bit",
            timeToFirstToken: 0.12,
            prefillTokensPerSecond: 420,
            generationTokensPerSecond: 112.5,
            promptTokenCount: 32,
            generatedTokenCount: 96,
            modelMemoryBytes: 2_400_000_000,
            peakMemoryBytes: 2_800_000_000,
            speculativeAcceptanceRate: nil,
            completedAt: .now
        )
        let entries = try await benchStore.append(BenchmarkHistoryEntry(result: sampleResult))
        #expect(entries.count == 1)
        #expect(entries.first?.modelName == "Qwen3-4B-4bit")
        #expect(entries.first?.generationTokensPerSecond == 112.5)

        // 3. MCP inputSchema extraction
        let toolsPayload = """
        {"jsonrpc":"2.0","id":2,"result":{"tools":[{"name":"search_files","description":"Search files","annotations":{"readOnlyHint":true},"inputSchema":{"type":"object","properties":{"query":{"type":"string"},"limit":{"type":"integer"}},"required":["query"]}}]}}
        """.data(using: .utf8)!
        let parsedTools = try LocalMCPJSONRPCCodec.parseToolsListResponse(
            data: toolsPayload,
            serverID: UUID(),
            serverName: "TestMCP"
        )
        #expect(parsedTools.count == 1)
        #expect(parsedTools[0].requiresExplicitConfirmation == false)
        #expect(parsedTools[0].inputSchemaSummary?.contains("query:string*") == true)

        // 4. iCloud deletion tombstone prevents resurrection
        let remoteDir = tempRoot.appendingPathComponent("iCloudRemote", isDirectory: true)
        let localDir = tempRoot.appendingPathComponent("LocalConv", isDirectory: true)
        let syncService = iCloudConversationSyncService(remoteDirectory: remoteDir)
        let convStore = LocalConversationStore(rootURL: localDir)

        let conv = LocalConversation(
            id: UUID(),
            title: "Temp Chat",
            createdAt: .now,
            updatedAt: .now,
            modelID: nil,
            modelName: nil,
            systemInstruction: nil,
            messages: []
        )
        try await syncService.pushConversation(conv)
        try await syncService.deleteRemoteConversation(id: conv.id)
        let summary = try await syncService.sync(with: convStore)
        #expect(summary.importedCount == 0)
        let restoredLocal = try await convStore.load().conversations
        #expect(restoredLocal.isEmpty)
    }

    @Test("coalesces engine stream batches off MainActor and extracts tool call cards")
    func streamCoalescerAndToolExtractor() async throws {
        // 1. ChatStreamCoalescer batching + immediate flush on metrics
        let (stream, continuation) = AsyncThrowingStream<LocalChatEngineUpdate, Error>.makeStream()
        continuation.yield(.prefillProgress(processed: 1, total: 100))
        continuation.yield(.prefillProgress(processed: 2, total: 100)) // below 2% delta from 0.01
        continuation.yield(.text("Hello "))
        continuation.yield(.text("world"))
        continuation.yield(.contextTokens(42))
        continuation.finish()

        let collector = StreamBatchCollector()
        try await ChatStreamCoalescer.consume(stream: stream, flushInterval: .seconds(5)) { batch in
            collector.batches.append(batch)
        }
        let batches = await MainActor.run { collector.batches }
        #expect(batches.count == 1)
        #expect(batches[0].textDelta == "Hello world")
        #expect(batches[0].tokenEventCount == 2)
        #expect(batches[0].contextTokenCount == 42)

        // 2. ToolEventCardExtractor
        let extracted = ToolEventCardExtractor.extract(
            from: "Intro\n<tool_call>{\"name\":\"search\"}</tool_call>\n<tool_result>ok</tool_result>\nDone."
        )
        #expect(extracted.cards.count == 2)
        #expect(extracted.cards[0].payload == "{\"name\":\"search\"}")
        #expect(extracted.cards[1].payload == "ok")
        #expect(extracted.cleanedText.contains("Intro"))
        #expect(extracted.cleanedText.contains("Done."))
        #expect(!extracted.cleanedText.contains("<tool_call>"))
        #expect(!extracted.cleanedText.contains("<tool_result>"))
    }

    @Test("self-heals corrupt library/workspace files, handles query-only HTTP target, and keeps KV quantization opt-in")
    func selfHealingAndSafetyGuards() async throws {
        // 1. KV quantization stays strictly opt-in by default
        let balanced = GenerationSettings(performanceProfile: .balanced)
        let lowMem = GenerationSettings(performanceProfile: .lowMemory)
        #expect(balanced.effectiveKVBits == nil)
        #expect(balanced.effectiveKVScheme == nil)
        #expect(lowMem.effectiveKVBits == nil)
        #expect(lowMem.effectiveKVScheme == nil)

        // 2. Query-only HTTP request target parses path as "/"
        let rawHTTP = Data("GET ?foo=bar HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n".utf8)
        let parsedHTTP = try LocalAPIServer.parseRequest(rawHTTP)
        #expect(parsedHTTP?.path == "/")

        // 3. Corrupt library.json self-heals via quarantine
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalMLXSelfHeal-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let libRoot = tempRoot.appendingPathComponent("Models", isDirectory: true)
        try FileManager.default.createDirectory(at: libRoot, withIntermediateDirectories: true)
        try Data("{corrupt-json".utf8).write(to: libRoot.appendingPathComponent("library.json"))
        let repo = ModelLibraryRepository(rootURL: libRoot)
        let libSnapshot = try await repo.load()
        #expect(libSnapshot.models.isEmpty)

        // 4. Workspace store creates & reads valid workspace safely
        let wsRoot = tempRoot.appendingPathComponent("Workspaces", isDirectory: true)
        let wsStore = LocalDocumentWorkspaceStore(rootURL: wsRoot)
        let validWS = try await wsStore.createWorkspace(named: "Valid Notes")
        let listed = try await wsStore.workspaces()
        #expect(listed.map(\.id) == [validWS.id])
    }
}

@MainActor
private final class StreamBatchCollector {
    var batches: [ChatStreamBatch] = []
}
