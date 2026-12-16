import Foundation
import Testing
@testable import Local_MLX

@Suite("MCP ecosystem, compatibility, and configuration security")
struct MCPIntegrationsTests {
    @Test("all curated MCP presets start disabled by default")
    func presetsStartDisabled() {
        for preset in LocalMCPServerPreset.allCases {
            #expect(!preset.defaultConfiguration.isEnabled)
            #expect(!preset.displayTitle.isEmpty)
            #expect(!preset.permissionScope.isEmpty)
        }
        #expect(LocalMCPServerPreset.allCases.count >= 8)
    }

    @Test("classifies local model tool-calling compatibility conservatively")
    func modelCompatibilityClassification() {
        #expect(LocalModelToolCallingSupport.classify(modelName: "mlx-community/Qwen3-8B-4bit") == .supported)
        #expect(
            LocalModelToolCallingSupport.classify(
                modelName: "mlx-community/Llama-3.2-3B-Instruct-4bit"
            ) == .supported
        )
        #expect(LocalModelToolCallingSupport.classify(modelName: "mlx-community/Qwen3-0.6B-4bit") == .experimental)
        #expect(
            LocalModelToolCallingSupport.classify(
                modelName: "mlx-community/Qwen1.5-0.5B-Chat-4bit"
            ) == .unsupported
        )
        #expect(LocalModelToolCallingSupport.classify(modelName: "custom/experimental-finetune") == .unverified)
    }

    @Test("exports redacted MCP configs and forces disabled state on import while blocking non-loopback URLs")
    func exportRedactionAndSafeImport() throws {
        let secretServer = LocalMCPServerConfiguration(
            name: "Private Git",
            transport: .stdio,
            commandOrURL: "uvx",
            arguments: ["mcp-server-git", "--token", "test_redacted_token_123", "API_KEY=abc123"],
            isEnabled: true
        )
        let loopbackServer = LocalMCPServerConfiguration(
            name: "Local Bridge",
            transport: .httpLocalhost,
            commandOrURL: "http://127.0.0.1:3001/mcp",
            arguments: [],
            isEnabled: true
        )

        let exportedData = try LocalMCPClientService.exportConfigurationsJSON(
            [secretServer, loopbackServer],
            redactSensitiveArguments: true
        )
        let exportedText = try #require(String(bytes: exportedData, encoding: .utf8))
        #expect(!exportedText.contains("test_redacted_token_123"))
        #expect(!exportedText.contains("abc123"))
        #expect(exportedText.contains("<REDACTED>"))

        let reimported = try LocalMCPClientService.importConfigurationsJSON(exportedData)
        #expect(reimported.count == 2)
        #expect(reimported.allSatisfy { !$0.isEnabled })

        // Rejects non-loopback remote HTTP server URLs
        let remoteJSON = """
        {
          "schemaVersion": 1,
          "servers": [
            {
              "id": "11111111-1111-4111-8111-111111111111",
              "name": "Remote",
              "transport": "httpLocalhost",
              "commandOrURL": "https://evil.example.com/mcp",
              "arguments": [],
              "isEnabled": true
            }
          ]
        }
        """
        do {
            _ = try LocalMCPClientService.importConfigurationsJSON(Data(remoteJSON.utf8))
            Issue.record("Expected nonLoopbackHostRejected error")
        } catch let error as LocalMCPError {
            #expect(error == .nonLoopbackHostRejected)
        }
    }
}
