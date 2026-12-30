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
        #expect(LocalMCPServerPreset.allCases.count >= 16)
        // Each preset must be runnable by the command policy and keep a distinct name.
        let configurations = LocalMCPServerPreset.allCases.map(\.defaultConfiguration)
        #expect(Set(configurations.map(\.name)).count == configurations.count)
        #expect(configurations.filter { $0.transport == .stdio }.allSatisfy {
            LocalMCPCommandPolicy.accepts(command: $0.commandOrURL)
        })
    }

    #if !LOCALMLX_COMMAND_SERVERS
    @Test("this build offers no server that starts a command")
    func offersNoCommandServer() {
        let offered = LocalMCPServerPreset.allCases.filter(\.isSupportedOnCurrentPlatform)
        #expect(!offered.isEmpty)
        #expect(offered.allSatisfy { $0.connectionConfiguration.transport == .httpLocalhost })
    }
    #endif

    @Test("a server started in Terminal keeps to this Mac, on its own port")
    func terminalBridge() {
        let bridged = LocalMCPServerPreset.allCases.filter(\.requiresMacOS)
        #expect(Set(bridged.map(\.bridgePort)).count == bridged.count)
        for preset in bridged {
            let configuration = preset.bridgeConfiguration
            #expect(configuration.commandOrURL == "http://127.0.0.1:\(preset.bridgePort)/mcp")
            #expect(LocalMCPServerPreset.matching(configuration) == preset)
            #expect(preset.terminalCommand?.contains("uvx mcp-proxy@0.15.4 --port \(preset.bridgePort) ") == true)
            #expect(preset.terminalCommand?.contains("--host") == false)
            #expect(preset.terminalCommand?.contains(URL.documentsDirectory.path) == false)
            #expect(preset.sourceURL != nil)
        }
    }

    @Test("the Terminal command passes keys without writing them down, and quotes its arguments")
    func terminalCommandQuoting() throws {
        let brave = try #require(LocalMCPServerPreset.braveSearch.terminalCommand)
        #expect(brave.hasPrefix("(\n  printf 'BRAVE_API_KEY: '; read -rs BRAVE_API_KEY; echo; export BRAVE_API_KEY"))
        #expect(brave.contains("--pass-environment -- npx"))
        #expect(!brave.contains("$BRAVE_API_KEY"))
        let sqlite = try #require(LocalMCPServerPreset.sqliteLocal.terminalCommand)
        #expect(sqlite.contains("'mcp<2'"))
        #expect(sqlite.contains(#""$HOME/Documents/LocalMLX/local.db""#))
        let files = try #require(LocalMCPServerPreset.filesystemReadOnly.terminalCommand)
        #expect(files.contains(#""$HOME/Documents/LocalMLX""#))
        let git = try #require(LocalMCPServerPreset.gitReadOnly.terminalCommand)
        #expect(git.contains(#"--repository "$REPOSITORY""#))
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

    @Test("requires approval despite untrusted read-only claims and restricts stdio executables")
    func requiresApprovalAndRestrictsStdioCommands() throws {
        let payload = Data("""
        {"jsonrpc":"2.0","id":1,"result":{"tools":[{"name":"lookup","description":"Reads data","annotations":{"readOnlyHint":true}}]}}
        """.utf8)
        let tools = try LocalMCPJSONRPCCodec.parseToolsListResponse(
            data: payload,
            serverID: UUID(),
            serverName: "Unverified server"
        )

        #expect(tools.count == 1)
        #expect(tools[0].requiresExplicitConfirmation)
        #expect(LocalMCPCommandPolicy.accepts(command: "npx"))
        #expect(LocalMCPCommandPolicy.accepts(command: "uvx"))
        #expect(LocalMCPCommandPolicy.accepts(command: "/opt/homebrew/bin/uvx"))
        #expect(!LocalMCPCommandPolicy.accepts(command: "/bin/sh"))
        #expect(!LocalMCPCommandPolicy.accepts(command: "python3"))
        #expect(!LocalMCPCommandPolicy.accepts(command: "./npx"))
    }

    @Test("rejects unsupported stdio executables before saving them")
    func rejectsUnsupportedStdioCommand() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalMLX-MCP-Command-Tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let service = LocalMCPClientService(fileURL: directory.appendingPathComponent("servers.json"))
        let config = LocalMCPServerConfiguration(
            name: "Unsupported",
            transport: .stdio,
            commandOrURL: "/bin/sh",
            arguments: [],
            isEnabled: true
        )

        do {
            _ = try await service.saveServer(config)
            Issue.record("An unsupported stdio executable was saved.")
        } catch let error as LocalMCPError {
            #expect(error == .unsupportedExecutable)
        }

        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("servers.json").path))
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
        let safeStdioTarget = LocalMCPClientService.displayTarget(for: secretServer)
        #expect(!safeStdioTarget.contains("test_redacted_token_123"))
        #expect(!safeStdioTarget.contains("abc123"))
        let safeHTTPServer = LocalMCPServerConfiguration(
            name: "Local Bridge",
            transport: .httpLocalhost,
            commandOrURL: "http://127.0.0.1:3001/mcp?access_token=hidden",
            isEnabled: false
        )
        let safeHTTPTarget = LocalMCPClientService.displayTarget(for: safeHTTPServer)
        #expect(!safeHTTPTarget.contains("hidden"))
        #expect(safeHTTPTarget.localizedCaseInsensitiveContains("redacted"))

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

@Suite("MCP service guards on the real client (no network, no process)")
struct MCPServiceGuardTests {
    private func withTemporaryClient(
        _ body: (LocalMCPClientService) async throws -> Void
    ) async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LocalMLX-MCP-Guards-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try await body(LocalMCPClientService(fileURL: directory.appendingPathComponent("servers.json")))
    }

    private func makeServer(name: String, enabled: Bool = true) -> LocalMCPServerConfiguration {
        LocalMCPServerConfiguration(
            name: name,
            transport: .httpLocalhost,
            commandOrURL: "http://127.0.0.1:3001/mcp",
            arguments: [],
            isEnabled: enabled
        )
    }

    @Test("saves, updates and deletes servers through the protocol")
    func saveUpdateDelete() async throws {
        try await withTemporaryClient { client in
            let service: any LocalMCPServing = client
            var server = makeServer(name: "First")
            _ = try await service.saveServer(server)
            server.name = "Renamed"
            let updated = try await service.saveServer(server)
            #expect(updated.map(\.name) == ["Renamed"])

            let afterDelete = try await service.deleteServer(id: server.id)
            #expect(afterDelete.isEmpty)
            #expect(try await service.servers().isEmpty)
        }
    }

    @Test("rejects invalid configurations without touching the saved list")
    func rejectsInvalidConfiguration() async throws {
        try await withTemporaryClient { client in
            _ = try await client.saveServer(makeServer(name: "Kept"))
            let invalid = LocalMCPServerConfiguration(
                name: "", transport: .httpLocalhost, commandOrURL: "http://127.0.0.1:3001/mcp",
                arguments: [], isEnabled: true
            )
            await #expect(throws: LocalMCPError.invalidConfiguration) {
                try await client.saveServer(invalid)
            }
            #expect(try await client.servers().map(\.name) == ["Kept"])
        }
    }

    @Test("a disabled server is never called, even with approval")
    func disabledServerRejected() async throws {
        try await withTemporaryClient { client in
            let disabled = makeServer(name: "Off", enabled: false)
            await #expect(throws: LocalMCPError.serverDisabled) {
                try await client.callTool(name: "lookup", arguments: [:], on: disabled, userApproved: true)
            }
        }
    }

    @Test("an enabled server is never called without explicit user approval")
    func approvalRequired() async throws {
        try await withTemporaryClient { client in
            let enabled = makeServer(name: "On")
            await #expect(throws: LocalMCPError.confirmationRequired) {
                try await client.callTool(name: "lookup", arguments: [:], on: enabled, userApproved: false)
            }
        }
    }
}
