import Foundation
import Testing
@testable import Local_MLX

@Suite("MCP folders and errors")
struct MCPFolderTests {
    @Test("the folder argument of the file, Git and spreadsheet servers is found")
    func findsFolderArguments() {
        for preset in [LocalMCPServerPreset.filesystemReadOnly, .markdownKnowledgeBase, .gitReadOnly, .spreadsheets] {
            #expect(preset.defaultConfiguration.folderPath?.hasPrefix(URL.documentsDirectory.path) == true)
        }
        #expect(LocalMCPServerPreset.timeZones.defaultConfiguration.folderPath == nil)
    }

    @Test("a chosen folder replaces the previous ones and is not exported")
    func usesChosenFolder() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "MCP folder \(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        var server = LocalMCPServerPreset.filesystemReadOnly.defaultConfiguration
        server.arguments.append("/another")

        let updated = try server.usingFolder(folder)

        #expect(updated.folderPath == folder.path)
        #expect(updated.arguments.count == 3)
        #expect(updated.folderBookmark != nil)
        let exported = try LocalMCPClientService.exportConfigurationsJSON([updated])
        #expect(!String(decoding: exported, as: UTF8.self).contains("folderBookmark"))
    }

    @Test("a path with spaces survives editing")
    func keepsSpaces() {
        let arguments = ["--allow-dir", "/Users/me/My Documents"]
        #expect(LocalMCPArgumentText.split(LocalMCPArgumentText.join(arguments)) == arguments)
    }

    @Test("the sandbox-friendly git is preferred over the system shim")
    func picksGit() {
        let tools = "/Library/Developer/CommandLineTools/usr/bin/git"
        #expect(LocalMCPCommandPolicy.gitExecutable { $0 == tools || $0 == "/usr/bin/git" } == tools)
        #expect(LocalMCPCommandPolicy.gitExecutable { $0 == "/usr/bin/git" } == nil)
    }

    #if os(macOS) && LOCALMLX_COMMAND_SERVERS
    @Test("a server that stops says why")
    func reportsWhatTheServerPrinted() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "MCP-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        // A shell stands in for npx: the sandbox does not run a script the app wrote itself.
        let command = folder.appending(path: "npx")
        try FileManager.default.createSymbolicLink(at: command, withDestinationURL: URL(filePath: "/bin/sh"))
        let session = PersistentStdioMCPSession(
            command: command.path,
            arguments: ["-c", "echo 'missing setting' >&2; exit 3"],
            signature: "test"
        )

        let error = await #expect(throws: LocalMCPError.self) {
            _ = try await session.send(method: "tools/list", paramsData: Data("{}".utf8))
        }

        #expect(error?.errorDescription?.contains("missing setting") == true)
        await session.invalidate()
    }
    #endif
}
