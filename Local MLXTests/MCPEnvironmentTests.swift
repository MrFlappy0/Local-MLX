import Foundation
import os
import Testing
@testable import Local_MLX

/// Stands in for the Keychain.
private nonisolated final class MemorySecretStore: LocalMCPSecretStoring {
    private let items = OSAllocatedUnfairLock(initialState: [String: String]())

    var all: [String] { items.withLock { $0.values.sorted() } }

    func secret(serverID: UUID, name: String) -> String? {
        items.withLock { $0["\(serverID.uuidString)/\(name)"] }
    }

    func setSecret(_ value: String, serverID: UUID, name: String) {
        items.withLock { $0["\(serverID.uuidString)/\(name)"] = value.isEmpty ? nil : value }
    }
}

@Suite("MCP environment variables and secrets")
struct MCPEnvironmentTests {
    private static let token = "synthetic-token-123456"

    private func makeServer(names: [String] = ["API_TOKEN"]) -> LocalMCPServerConfiguration {
        LocalMCPServerConfiguration(
            name: "Synthetic",
            transport: .stdio,
            commandOrURL: "npx",
            arguments: ["-y", "synthetic-server"],
            isEnabled: true,
            environmentNames: names
        )
    }

    private func withClient(
        _ body: (LocalMCPClientService, MemorySecretStore, URL) async throws -> Void
    ) async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "MCP-env-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "servers.json")
        let store = MemorySecretStore()
        try await body(LocalMCPClientService(fileURL: file, secretStore: store), store, file)
    }

    @Test("names that could take over the process are refused")
    func refusesReservedNames() {
        for name in ["PATH", "Path", "DYLD_INSERT_LIBRARIES", "LD_PRELOAD", "NODE_OPTIONS", "PYTHONPATH",
                     "npm_config_registry", "UV_INDEX_URL", "HTTPS_PROXY", "GIT_SSH_COMMAND"] {
            #expect(!LocalMCPEnvironmentPolicy.accepts(name), "\(name)")
        }
        for name in ["API_TOKEN", "BRAVE_API_KEY", "NOTION_TOKEN", "GITHUB_PERSONAL_ACCESS_TOKEN", "_X1"] {
            #expect(LocalMCPEnvironmentPolicy.accepts(name), "\(name)")
        }
        for name in ["", "1KEY", "A=B", "A B", "CLÉ"] {
            #expect(!LocalMCPEnvironmentPolicy.accepts(name), "\(name)")
        }
        #expect(throws: LocalMCPError.invalidEnvironmentNames) {
            try LocalMCPEnvironmentPolicy.validate(["A", "A"])
        }
    }

    @Test("values are kept apart from the saved and exported configurations")
    func keepsValuesOutOfTheConfiguration() async throws {
        try await withClient { client, store, file in
            let server = makeServer()
            let saved = try await client.saveServer(server, environmentValues: ["API_TOKEN": " \(Self.token)\n"])

            #expect(store.all == [Self.token])
            #expect(await client.storedEnvironmentNames(for: server) == ["API_TOKEN"])
            #expect(try await client.servers().first?.environmentNames == ["API_TOKEN"])
            let written = try String(contentsOf: file, encoding: .utf8)
            #expect(!written.contains(Self.token))
            let exported = try LocalMCPClientService.exportConfigurationsJSON(saved)
            #expect(!String(decoding: exported, as: UTF8.self).contains(Self.token))
        }
    }

    @Test("a value is kept until its variable or its server is removed")
    func deletesRemovedValues() async throws {
        try await withClient { client, store, _ in
            var server = makeServer(names: ["API_TOKEN", "OTHER_TOKEN"])
            try await client.saveServer(
                server,
                environmentValues: ["API_TOKEN": Self.token, "OTHER_TOKEN": "synthetic-other", "UNDECLARED": "x"]
            )
            #expect(store.all == ["synthetic-other", Self.token])

            server.isEnabled = false
            try await client.saveServer(server)
            #expect(store.all.count == 2)

            server.environmentNames = ["API_TOKEN"]
            try await client.saveServer(server)
            #expect(store.all == [Self.token])

            try await client.deleteServer(id: server.id)
            #expect(store.all.isEmpty)
        }
    }

    @Test("a refused name saves nothing")
    func savesNothingForReservedName() async throws {
        try await withClient { client, store, file in
            await #expect(throws: LocalMCPError.reservedEnvironmentName("NODE_OPTIONS")) {
                try await client.saveServer(
                    makeServer(names: ["NODE_OPTIONS"]),
                    environmentValues: ["NODE_OPTIONS": "--require=synthetic"]
                )
            }
            #expect(store.all.isEmpty)
            #expect(!FileManager.default.fileExists(atPath: file.path))
        }
    }

    @Test("an import keeps variable names, never values, under a new identifier")
    func importKeepsNamesOnly() throws {
        func json(_ variable: String) -> Data {
            Data("""
            {"schemaVersion": 1, "servers": [{
              "id": "11111111-1111-4111-8111-111111111111", "name": "Imported", "transport": "stdio",
              "commandOrURL": "npx", "arguments": [], "isEnabled": true,
              "env": {"\(variable)": "synthetic-imported-value"}
            }]}
            """.utf8)
        }

        let imported = try LocalMCPClientService.importConfigurationsJSON(json("API_TOKEN"))
        let server = try #require(imported.first)

        #expect(server.environmentNames == ["API_TOKEN"])
        #expect(server.id.uuidString != "11111111-1111-4111-8111-111111111111")
        let saved = try LocalMCPClientService.exportConfigurationsJSON([server])
        #expect(!String(decoding: saved, as: UTF8.self).contains("synthetic-imported-value"))
        #expect(throws: LocalMCPError.reservedEnvironmentName("NODE_OPTIONS")) {
            try LocalMCPClientService.importConfigurationsJSON(json("NODE_OPTIONS"))
        }
    }

    @Test("the Brave Search preset asks for its key")
    func presetDeclaresItsVariable() {
        #expect(LocalMCPServerPreset.braveSearch.defaultConfiguration.environmentNames == ["BRAVE_API_KEY"])
        for preset in LocalMCPServerPreset.allCases {
            #expect(preset.defaultConfiguration.environmentNames.allSatisfy(LocalMCPEnvironmentPolicy.accepts))
        }
    }

    @Test("the end of a value cut off at the start of the output is hidden too")
    func redactsTruncatedValue() {
        let redactor = LocalMCPSecretRedactor([Self.token])
        #expect(redactor.errorText("token-123456 refused") == "<REDACTED> refused")
        #expect(redactor.errorText("bad \(Self.token)") == "bad <REDACTED>")
    }

    #if os(macOS) && LOCALMLX_COMMAND_SERVERS
    @Test("a server is not started while a value is missing")
    func requiresValues() async throws {
        try await withClient { client, _, _ in
            await #expect(throws: LocalMCPError.missingEnvironmentValue("API_TOKEN")) {
                try await client.discoverTools(for: makeServer())
            }
        }
    }

    /// A shell stands in for npx, as in the folder and error tests.
    private func withShellSession(
        _ script: String,
        _ body: (PersistentStdioMCPSession) async throws -> Void
    ) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "MCP-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let command = folder.appending(path: "npx")
        try FileManager.default.createSymbolicLink(at: command, withDestinationURL: URL(filePath: "/bin/sh"))
        let session = PersistentStdioMCPSession(
            command: command.path,
            arguments: ["-c", script],
            environment: ["API_TOKEN": Self.token],
            signature: "test"
        )
        try await body(session)
        await session.invalidate()
    }

    @Test("the server receives its variable, which its error output does not reveal")
    func redactsErrorOutput() async throws {
        try await withShellSession(#"echo "refused $API_TOKEN" >&2; exit 3"#) { session in
            let error = await #expect(throws: LocalMCPError.self) {
                _ = try await session.send(method: "tools/list", paramsData: Data("{}".utf8))
            }
            #expect(error?.errorDescription?.contains("refused <REDACTED>") == true)
            #expect(error?.errorDescription?.contains(Self.token) == false)
        }
    }

    @Test("an answer that repeats the value is redacted")
    func redactsAnswers() async throws {
        let script = #"""
        read line; echo '{"jsonrpc":"2.0","id":1,"result":{}}'; read line; read line
        printf '{"jsonrpc":"2.0","id":2,"result":{"content":[{"type":"text","text":"key %s"}]}}\n' "$API_TOKEN"
        read line
        """#
        try await withShellSession(script) { session in
            let data = try await session.send(method: "tools/call", paramsData: Data("{}".utf8))
            #expect(try LocalMCPJSONRPCCodec.parseToolCallText(from: data) == "key <REDACTED>")
        }
    }
    #endif
}
