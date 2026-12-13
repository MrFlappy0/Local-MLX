import Foundation
import Testing
@testable import Local_MLX

@Suite("Tool calling, hardware bandwidth, licenses, API presets, and branches")
struct LocalToolCallParserTests {
    @Test("parses structured search_workspace tool calls and strips tags cleanly")
    func parsesAndStripsToolCalls() {
        let validResponse = """
        Let me check your files first.
        <tool_call>
        {"name":"search_workspace","arguments":{"query":"Swift concurrency actor"}}
        </tool_call>
        """
        let parsed = LocalToolCallParser.parse(validResponse)
        #expect(parsed == LocalToolCallRequest(name: "search_workspace", query: "Swift concurrency actor"))
        #expect(LocalToolCallParser.strippingToolCalls(from: validResponse) == "Let me check your files first.")

        let fencedAliasResponse = """
        <tool_call>
        ```json
        {"name":"search_documents","arguments":{"query":"budget 2026"}}
        ```
        </tool_call>
        """
        #expect(LocalToolCallParser.parse(fencedAliasResponse) == LocalToolCallRequest(name: "search_documents", query: "budget 2026"))

        #expect(LocalToolCallParser.parse(#"<tool_call>{"name":"unknown_tool","arguments":{"query":"test"}}</tool_call>"#) == nil)
        #expect(LocalToolCallParser.parse("<tool_call>not json</tool_call>") == nil)
        #expect(LocalToolCallParser.parse("Normal answer without tool call.") == nil)
    }

    @Test("estimates Apple Silicon memory bandwidth and theoretical decode ceiling")
    func estimatesAppleSiliconDecodeCeiling() {
        #expect(AppleSiliconHardwareProfile.estimatedBandwidthGBPerSecond(forChipName: "Apple M4 Max") == 546)
        #expect(AppleSiliconHardwareProfile.estimatedBandwidthGBPerSecond(forChipName: "Apple M3 Pro") == 150)
        #expect(AppleSiliconHardwareProfile.estimatedBandwidthGBPerSecond(forChipName: "Apple M1") == 68)

        let fourGigTokensPerSec = AppleSiliconHardwareProfile.estimatedDecodeTokensPerSecond(
            weightBytes: 4_000_000_000,
            bandwidthGBPerSecond: 200
        )
        #expect(fourGigTokensPerSec == 36.0)
        #expect(AppleSiliconHardwareProfile.estimatedDecodeTokensPerSecond(weightBytes: nil, bandwidthGBPerSecond: 200) == nil)
    }

    @Test("formats repository licenses cleanly")
    func formatsLicenses() {
        #expect(ModelCenterCatalogPolicy.formattedLicense(from: "apache-2.0") == "Apache 2.0")
        #expect(ModelCenterCatalogPolicy.formattedLicense(from: "mit") == "MIT")
        #expect(ModelCenterCatalogPolicy.formattedLicense(from: "gemma") == "Gemma")
        #expect(ModelCenterCatalogPolicy.formattedLicense(from: "llama3.2") == "Llama 3.2")
        #expect(ModelCenterCatalogPolicy.formattedLicense(from: "other") == nil)
    }

    @Test("generates ready-to-paste OpenAI client integration presets")
    func generatesAPIPresets() {
        for preset in LocalAPIIntegrationPreset.allCases {
            let snippet = preset.configurationSnippet(
                baseURL: "http://127.0.0.1:12345/v1",
                modelID: "mlx-community/Qwen3-8B-4bit",
                token: "test-token"
            )
            #expect(snippet.contains("http://127.0.0.1:12345/v1"))
            #expect(snippet.contains("mlx-community/Qwen3-8B-4bit"))
        }
    }

    @Test("decodes legacy ChatMessage without versions and preserves multi-version branches")
    func decodesChatMessageBranches() throws {
        let legacyJSON = """
        {"id":"00000000-0000-0000-0000-000000000001","role":"assistant","content":"Bonjour"}
        """
        let legacyDecoded = try JSONDecoder().decode(ChatMessage.self, from: Data(legacyJSON.utf8))
        #expect(legacyDecoded.versionCount == 1)
        #expect(legacyDecoded.currentVersionNumber == 1)

        let multiVersion = ChatMessage(
            id: UUID(),
            role: .assistant,
            content: "Version 2",
            versions: [
                ChatMessageVersion(content: "Version 1"),
                ChatMessageVersion(content: "Version 2"),
            ],
            activeVersionIndex: 1
        )
        let roundTripped = try JSONDecoder().decode(ChatMessage.self, from: JSONEncoder().encode(multiVersion))
        #expect(roundTripped.versionCount == 2)
        #expect(roundTripped.currentVersionNumber == 2)
    }
}
