import Testing

@testable import Local_MLX

@Suite("MCP node launcher")
struct MCPNodeLauncherTests {
    @Test("starts an npx package through node and keeps each argument whole")
    func rewritesPlainCommand() throws {
        let arguments = try #require(LocalMCPNodeLauncher.arguments(
            command: "/opt/homebrew/bin/npx",
            arguments: ["-y", "@scope/server@1.0", "/My Folder/it's $HOME"]
        ))

        #expect(arguments.prefix(4) == ["-y", "--package", "@scope/server@1.0", "-c"])
        #expect(arguments.count == 5)
        #expect(arguments.last?.contains("-- '@scope/server@1.0'") == true)
        #expect(arguments.last?.hasSuffix(" '/My Folder/it'\\''s $HOME'") == true)
    }

    @Test("leaves other commands and npx forms alone", arguments: [
        ["uvx", "mcp-server-time"],
        ["npx", "-y", "--package", "server", "tool"],
        ["npx", "-y"],
    ])
    func leavesOtherForms(command: [String]) {
        #expect(LocalMCPNodeLauncher.arguments(command: command[0], arguments: Array(command.dropFirst())) == nil)
    }
}
