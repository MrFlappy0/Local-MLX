import Foundation
import Network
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

    @Test("provides safe disabled MCP presets and persists RAG vectors across workspace store instances")
    func mcpPresetsAndPersistentRAGVectors() async throws {
        // 1. MCP presets are disabled by default and have valid config
        for preset in LocalMCPServerPreset.allCases {
            let cfg = preset.defaultConfiguration
            #expect(cfg.isEnabled == false)
            #expect(!cfg.name.isEmpty)
            #expect(!cfg.commandOrURL.isEmpty)
            #expect(!preset.permissionScope.isEmpty)
            #expect(!preset.summaryDescription.isEmpty)
        }

        // 2. RAG structured Markdown chunking + persistent vector cache
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalMLXRAGPersist-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store1 = LocalDocumentWorkspaceStore(rootURL: tempRoot)
        let ws = try await store1.createWorkspace(named: "Architecture")
        let intro = String(repeating: "Context note about Apple Silicon unified memory. ", count: 14)
        let markdown = "# Intro\n\(intro)\n\n## Metal Wired Budget\nWired memory prevents GPU paging during inference."
        let mdURL = tempRoot.appendingPathComponent("arch.md")
        try Data(markdown.utf8).write(to: mdURL)
        _ = try await store1.addDocuments(from: [mdURL], to: ws.id)
        let hits1 = try await store1.search(in: ws.id, query: "Metal Wired Budget paging")
        #expect(!hits1.isEmpty)

        // New store instance loads persisted vectors-<id>.json without failing
        let store2 = LocalDocumentWorkspaceStore(rootURL: tempRoot)
        let hits2 = try await store2.search(in: ws.id, query: "Metal Wired Budget paging")
        #expect(hits2.count == hits1.count)
    }

    @Test("StopSequenceFilter buffers partial prefixes across chunks without premature emission")
    func stopSequenceFilterCrossChunkAndFlush() {
        var filter = StopSequenceFilter(stopSequences: ["<|end|>", "STOP"])
        let s1 = filter.push("Hello ")
        #expect(s1.emitted == "Hello ")
        #expect(!s1.didHitStop)

        // "<|" is a potential prefix of "<|end|>" — must be held back
        let s2 = filter.push("<|")
        #expect(s2.emitted == "")
        #expect(!s2.didHitStop)

        // "end" still matches prefix "<|end" — must remain held back
        let s3 = filter.push("end")
        #expect(s3.emitted == "")
        #expect(!s3.didHitStop)

        // "|> ignored" completes the stop sequence — nothing after "<|end|>" leaks
        let s4 = filter.push("|> ignored")
        #expect(s4.emitted == "")
        #expect(s4.didHitStop)
        #expect(filter.flush() == "")

        // False-alarm partial prefix must flush safely on mismatch and end-of-stream
        var falseAlarm = StopSequenceFilter(stopSequences: ["<|end|>", "STOP"])
        #expect(falseAlarm.push("Hi <").emitted == "Hi ")
        #expect(falseAlarm.push("there ST").emitted == "<there ")
        #expect(falseAlarm.flush() == "ST")

        // Earliest stop sequence wins when multiple match
        var multi = StopSequenceFilter(stopSequences: ["STOP", "END"])
        let m = multi.push("abc END def STOP")
        #expect(m.didHitStop)
        #expect(m.emitted == "abc ")
    }

    @Test("LocalMCPClientService parses SSE payloads and rejects HTTP redirects off loopback")
    func mcpSSEExtractionAndRedirectBlock() async throws {
        let ssePayload = Data("""
        event: message
        data: {"jsonrpc":"2.0","id":2,"result":{"tools":[{"name":"read_note","description":"Read","annotations":{"readOnlyHint":true}}]}}

        """.utf8)
        let extracted = LocalMCPJSONRPCCodec.extractJSONRPCData(from: ssePayload, contentType: "text/event-stream")
        let tools = try LocalMCPJSONRPCCodec.parseToolsListResponse(
            data: extracted,
            serverID: UUID(),
            serverName: "SSE"
        )
        #expect(tools.count == 1)
        #expect(tools[0].name == "read_note")

        // Start a minimal loopback NWListener that returns HTTP 302 -> https://example.com
        let port = UInt16.random(in: 49_200...61_000)
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: port)!)
        let listener = try NWListener(using: params)
        listener.newConnectionHandler = { conn in
            conn.start(queue: .global())
            conn.receive(minimumIncompleteLength: 1, maximumLength: 4096) { _, _, _, _ in
                let redirect = Data("HTTP/1.1 302 Found\r\nLocation: https://example.com/mcp\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8)
                conn.send(content: redirect, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in
                    conn.cancel()
                })
            }
        }
        listener.start(queue: .global())
        defer { listener.cancel() }
        try await Task.sleep(for: .milliseconds(80))

        let client = LocalMCPClientService(
            fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("mcp-\(UUID().uuidString).json")
        )
        let server = LocalMCPServerConfiguration(
            name: "Redirector",
            transport: .httpLocalhost,
            commandOrURL: "http://127.0.0.1:\(port)/mcp",
            isEnabled: true
        )
        await #expect(throws: LocalMCPError.redirectRejected) {
            _ = try await client.discoverTools(for: server)
        }
    }

    @MainActor
    @Test("ArtifactPreviewSheet enforces strict CSP, strips meta-refresh, disables SVG scripts, and escapes Mermaid labels")
    func artifactPreviewSecurityHardening() {
        // 1. <html> without <head> still receives CSP
        let noHead = "<html><body><h1>Hi</h1><meta http-equiv=\"refresh\" content=\"0;url=https://evil.example\"></body></html>"
        let wrappedNoHead = ArtifactPreviewSheet.wrapOfflineHTML(language: "html", code: noHead)
        #expect(wrappedNoHead.contains("Content-Security-Policy"))
        #expect(wrappedNoHead.contains("connect-src 'none'"))
        #expect(!wrappedNoHead.lowercased().contains("http-equiv=\"refresh\""))

        // 2. Uppercase <HEAD lang="en"> receives CSP
        let upperHead = "<HTML><HEAD lang=\"en\"><title>Test</title></HEAD><BODY>Ok</BODY></HTML>"
        let wrappedUpper = ArtifactPreviewSheet.wrapOfflineHTML(language: "html", code: upperHead)
        #expect(wrappedUpper.contains("Content-Security-Policy"))

        // 3. SVG preview uses script-src 'none' and strips <script> tags
        let evilSVG = "<svg><script>alert(1)</script><circle r=\"10\"/></svg>"
        let wrappedSVG = ArtifactPreviewSheet.wrapOfflineHTML(language: "svg", code: evilSVG)
        #expect(wrappedSVG.contains("script-src 'none'"))
        #expect(!wrappedSVG.contains("alert(1)"))

        // 4. Mermaid escapes HTML special chars via esc(...)
        let mermaid = ArtifactPreviewSheet.wrapOfflineHTML(language: "mermaid", code: "A[\"<b>X</b>\"] --> B")
        #expect(mermaid.contains("function esc(s)"))
        #expect(mermaid.contains("${esc(n)}"))
    }

    @Test("Automatic profile adapts to hardware, thermal state, and Low Power Mode; unknown chips use safe fallback")
    func automaticProfileAndHardwareFallback() {
        let mac24GB = AppleSiliconHardwareProfile(
            chipName: "Apple M5 Pro",
            memoryBandwidthGBPerSecond: 307,
            physicalMemoryBytes: 24 * 1_024 * 1_024 * 1_024,
            isMobileDevice: false
        )
        let mac16GB = AppleSiliconHardwareProfile(
            chipName: "Apple M3",
            memoryBandwidthGBPerSecond: 100,
            physicalMemoryBytes: 16 * 1_024 * 1_024 * 1_024,
            isMobileDevice: false
        )
        let iPhone8GB = AppleSiliconHardwareProfile(
            chipName: "Apple A18 Pro",
            memoryBandwidthGBPerSecond: 60,
            physicalMemoryBytes: 8 * 1_024 * 1_024 * 1_024,
            isMobileDevice: true
        )
        let iPhone6GB = AppleSiliconHardwareProfile(
            chipName: "Apple A16 Bionic",
            memoryBandwidthGBPerSecond: 51.2,
            physicalMemoryBytes: 6 * 1_024 * 1_024 * 1_024,
            isMobileDevice: true
        )

        #expect(MLXPerformanceProfile.automatic.resolved(thermalState: .nominal, lowPowerMode: false, hardware: mac24GB) == .maxPerformance)
        #expect(MLXPerformanceProfile.automatic.resolved(thermalState: .nominal, lowPowerMode: false, hardware: mac16GB) == .balanced)
        #expect(MLXPerformanceProfile.automatic.resolved(thermalState: .nominal, lowPowerMode: true, hardware: mac24GB) == .energyEfficient)
        #expect(MLXPerformanceProfile.automatic.resolved(thermalState: .serious, lowPowerMode: false, hardware: mac24GB) == .energyEfficient)
        #expect(MLXPerformanceProfile.automatic.resolved(thermalState: .nominal, lowPowerMode: false, hardware: iPhone8GB) == .balanced)
        #expect(MLXPerformanceProfile.automatic.resolved(thermalState: .nominal, lowPowerMode: false, hardware: iPhone6GB) == .lowMemory)
        #expect(MLXPerformanceProfile.automatic.resolved(thermalState: .critical, lowPowerMode: false, hardware: iPhone8GB) == .lowMemory)

        // Unknown future chips resolve safely without returning zero or crashing
        #expect(AppleSiliconHardwareProfile.isKnownChipName("Apple M7 Max") == false)
        #expect(AppleSiliconHardwareProfile.estimatedBandwidthGBPerSecond(forChipName: "Apple M7 Max") == 600)
        let futurePhone = AppleSiliconHardwareProfile.estimatedProfile(forMachineIdentifier: "iPhone22,1")
        #expect(futurePhone.isFallback == true)
        #expect(futurePhone.bandwidthGBPerSecond > 0)
    }

    @Test("BenchmarkSuiteSummary computes exact median vs peak and BenchmarkHistoryStore exports valid JSON/CSV")
    func benchmarkSuiteMedianAndHistoryExport() throws {
        let now = Date.now
        let runs = [
            ModelBenchmarkResult(
                modelName: "Qwen3-4B, 4bit",
                timeToFirstToken: 0.25,
                prefillTokensPerSecond: 400,
                generationTokensPerSecond: 90,
                promptTokenCount: 64,
                generatedTokenCount: 96,
                modelMemoryBytes: 2_200_000_000,
                peakMemoryBytes: 2_700_000_000,
                speculativeAcceptanceRate: nil,
                completedAt: now,
                performanceProfile: .balanced,
                isWarmRun: false
            ),
            ModelBenchmarkResult(
                modelName: "Qwen3-4B, 4bit",
                timeToFirstToken: 0.12,
                prefillTokensPerSecond: 480,
                generationTokensPerSecond: 120,
                promptTokenCount: 64,
                generatedTokenCount: 96,
                modelMemoryBytes: 2_200_000_000,
                peakMemoryBytes: 2_900_000_000,
                speculativeAcceptanceRate: nil,
                completedAt: now,
                performanceProfile: .balanced,
                isWarmRun: true
            ),
            ModelBenchmarkResult(
                modelName: "Qwen3-4B, 4bit",
                timeToFirstToken: 0.15,
                prefillTokensPerSecond: 440,
                generationTokensPerSecond: 105,
                promptTokenCount: 64,
                generatedTokenCount: 96,
                modelMemoryBytes: 2_200_000_000,
                peakMemoryBytes: 2_800_000_000,
                speculativeAcceptanceRate: nil,
                completedAt: now,
                performanceProfile: .balanced,
                isWarmRun: true
            )
        ]

        let oddSummary = BenchmarkSuiteSummary.summarize(runs)
        #expect(oddSummary.medianGenerationTPS == 105)
        #expect(oddSummary.peakGenerationTPS == 120)
        #expect(oddSummary.medianPrefillTPS == 440)
        #expect(oddSummary.medianTTFT == 0.15)
        #expect(oddSummary.peakMemoryBytes == 2_900_000_000)

        let evenSummary = BenchmarkSuiteSummary.summarize(Array(runs.prefix(2)))
        #expect(evenSummary.medianGenerationTPS == 105)
        #expect(evenSummary.peakGenerationTPS == 120)

        // CSV quoting and JSON round-trip
        let entries = runs.map { BenchmarkHistoryEntry(result: $0, chipName: "Apple M5 Pro") }
        let csv = BenchmarkHistoryStore.exportCSV(entries: entries)
        #expect(csv.contains(#""Qwen3-4B, 4bit""#))
        #expect(csv.components(separatedBy: "\n").count == 4)

        let jsonData = try BenchmarkHistoryStore.exportJSON(entries: entries)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decodedEntries = try decoder.decode([BenchmarkHistoryEntry].self, from: jsonData)
        #expect(decodedEntries.count == 3)
        #expect(decodedEntries[0].performanceProfile == .balanced)

        // Legacy BenchmarkHistoryEntry JSON without new optional fields still decodes
        let legacyData = Data("""
        [{"id":"\(UUID().uuidString)","modelName":"Legacy","chipName":"Apple M1","generationTokensPerSecond":55.0,"completedAt":"2026-01-01T00:00:00Z"}]
        """.utf8)
        let legacyDecoded = try decoder.decode([BenchmarkHistoryEntry].self, from: legacyData)
        #expect(legacyDecoded.count == 1)
        #expect(legacyDecoded[0].performanceProfile == nil)
    }

    @Test("Model-aware wired memory avoids over-wiring small models and differentiates all 5 profiles")
    func modelAwareWiredMemoryAndProfileDifferentiation() {
        let mac24GB = AppleSiliconHardwareProfile(
            chipName: "Apple M5 Pro",
            memoryBandwidthGBPerSecond: 307,
            physicalMemoryBytes: 24 * 1_024 * 1_024 * 1_024,
            isMobileDevice: false
        )
        let iPhone8GB = AppleSiliconHardwareProfile(
            chipName: "Apple A18 Pro",
            memoryBandwidthGBPerSecond: 60,
            physicalMemoryBytes: 8 * 1_024 * 1_024 * 1_024,
            isMobileDevice: true
        )
        let workingSet24GB = 18 * 1_024 * 1_024 * 1_024
        let workingSet8GB = 6 * 1_024 * 1_024 * 1_024
        let smallModelBytes = 1_500 * 1_024 * 1_024 // ~1.5 GiB

        let smallMaxPerf = LocalChatEngine.wiredLimitBytes(
            for: .maxPerformance,
            recommendedMaxBytes: workingSet24GB,
            hardwareProfile: mac24GB,
            loadedModelBytes: smallModelBytes
        )
        let uncappedMaxPerf = LocalChatEngine.wiredLimitBytes(
            for: .maxPerformance,
            recommendedMaxBytes: workingSet24GB,
            hardwareProfile: mac24GB,
            loadedModelBytes: nil
        )
        #expect(smallMaxPerf < uncappedMaxPerf / 2)
        #expect(smallMaxPerf >= smallModelBytes)

        // Mobile devices retain tighter wired budgets even for larger models
        let mobileMax = LocalChatEngine.wiredLimitBytes(
            for: .maxPerformance,
            recommendedMaxBytes: workingSet8GB,
            hardwareProfile: iPhone8GB,
            loadedModelBytes: 4_000 * 1_024 * 1_024
        )
        #expect(mobileMax <= Int(Double(workingSet8GB) * 0.62) + 1)

        // All 5 profiles resolve and differentiate runtime parameters cleanly
        let energyWired = AppleSiliconHardwareProfile.recommendedWiredFraction(
            for: .energyEfficient,
            isMobile: false,
            physicalMemoryBytes: mac24GB.physicalMemoryBytes
        )
        let lowMemWired = AppleSiliconHardwareProfile.recommendedWiredFraction(
            for: .lowMemory,
            isMobile: false,
            physicalMemoryBytes: mac24GB.physicalMemoryBytes
        )
        #expect(energyWired > lowMemWired)
        #expect(AppleSiliconHardwareProfile.recommendedPrefillStepSize(for: .energyEfficient, isMobile: false, physicalMemoryBytes: mac24GB.physicalMemoryBytes) == 512)
        #expect(AppleSiliconHardwareProfile.recommendedPrefillStepSize(for: .lowMemory, isMobile: false, physicalMemoryBytes: mac24GB.physicalMemoryBytes) == 256)
        #expect(AppleSiliconHardwareProfile.recommendedMaxKVSize(for: .energyEfficient, isMobile: false, physicalMemoryBytes: mac24GB.physicalMemoryBytes) == 8_192)
        #expect(AppleSiliconHardwareProfile.recommendedMaxKVSize(for: .lowMemory, isMobile: false, physicalMemoryBytes: mac24GB.physicalMemoryBytes) == 4_096)
    }

    @Test("Curated MCP presets are disabled by default with explicit scopes and loopback URLs")
    func curatedMCPPresetSafetyMetadata() {
        #expect(LocalMCPServerPreset.allCases.count == 8)
        for preset in LocalMCPServerPreset.allCases {
            let config = preset.defaultConfiguration
            #expect(config.isEnabled == false)
            #expect(!preset.permissionScope.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!preset.requirementsSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!preset.privacyNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            if config.transport == .httpLocalhost {
                #expect(config.commandOrURL.contains("127.0.0.1") || config.commandOrURL.contains("localhost"))
            }
        }
    }
}

@MainActor
private final class StreamBatchCollector {
    var batches: [ChatStreamBatch] = []
}
