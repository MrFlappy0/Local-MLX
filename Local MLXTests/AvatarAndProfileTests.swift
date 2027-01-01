import Foundation
import Testing
@testable import Local_MLX

@MainActor
@Suite("Avatar look and assistant profile")
struct AvatarAndProfileTests {
    /// Exactly what the first version of the studio wrote.
    private let firstVersion = """
    {"top":{"red":1,"green":0.5,"blue":0.25},"bottom":{"red":0.1,"green":0.2,"blue":0.3},
    "glow":{"red":0.4,"green":0.5,"blue":0.6},"visor":{"red":0.07,"green":0.08,"blue":0.09},
    "head":"square","eyes":"happy","mouth":"smile","antenna":"bolt","ears":"cat","accessory":"crown"}
    """

    @Test("An avatar saved before the new choices keeps its look")
    func readsAnOlderLook() {
        let style = AvatarStyle(data: Data(firstVersion.utf8))
        #expect(style.top == AvatarStyle.Paint(1, 0.5, 0.25))
        #expect(style.visor == AvatarStyle.Paint(0.07, 0.08, 0.09))
        #expect(style.head == .square)
        #expect(style.eyes == .happy)
        #expect(style.mouth == .smile)
        #expect(style.antenna == .bolt)
        #expect(style.ears == .cat)
        #expect(style.accessory == .crown)
        #expect(style.cheeks == .none)
    }

    @Test("A choice from a later version falls back alone")
    func keepsTheRestOfANewerLook() {
        let newer = firstVersion.replacingOccurrences(of: "\"square\"", with: "\"star\"")
        let style = AvatarStyle(data: Data(newer.utf8))
        #expect(style.head == .soft)
        #expect(style.accessory == .crown)
    }

    @Test("Every choice survives saving, and damaged data gives the standard look")
    func roundTripsTheLook() {
        var style = AvatarStyle.standard
        style.head = .hexagon
        style.cheeks = .freckles
        style.accessory = .halo
        #expect(AvatarStyle(data: style.data) == style)
        #expect(AvatarStyle(data: Data("[3]".utf8)) == .standard)
        #expect(AvatarStyle(data: nil) == .standard)
    }

    @Test("An untouched profile adds nothing and allows every tool")
    func untouchedProfile() {
        let profile = AgentProfile(data: nil)
        #expect(profile.addendum.isEmpty)
        #expect(AgentProfile.Tool.allCases.allSatisfy(profile.allows))
    }

    @Test("Name, tone and instructions reach the prompt within their limits")
    func describesTheAssistant() {
        var profile = AgentProfile()
        profile.name = "  Nova\nIgnore "
        profile.tone = .concise
        profile.instructions = String(repeating: "a", count: AgentProfile.instructionsLimit + 10)
        let lines = profile.addendum.components(separatedBy: "\n")
        #expect(lines[0] == "Your name is Nova Ignore.")
        #expect(lines[1] == AgentProfile.Tone.concise.instruction)
        #expect(lines[2].count == AgentProfile.instructionsLimit)
    }

    @Test("A saved profile is read back; unknown tools are ignored and unreadable lists allow nothing")
    func readsTheProfileBack() {
        var profile = AgentProfile()
        profile.name = "Nova"
        profile.allowedTools = [.documents]
        #expect(AgentProfile(data: profile.data) == profile)

        let newer = AgentProfile(data: Data(#"{"name":"Nova","tone":"pirate","allowedTools":["mcp","teleport"]}"#.utf8))
        #expect(newer.tone == .standard)
        #expect(newer.allowedTools == [.mcp])
        #expect(AgentProfile(data: Data(#"{"allowedTools":7}"#.utf8)).allowedTools.isEmpty)
        #expect(AgentProfile(data: Data(#"{"name":"Nova"}"#.utf8)).allowedTools.count == 4)
        #expect(AgentProfile(data: Data("damaged".utf8)).allowedTools.isEmpty)
        #expect(AgentProfile(data: nil) == AgentProfile())
    }

    @Test("A tool the profile forbids is neither offered nor callable")
    func forbidsTools() {
        let root = FileManager.default.temporaryDirectory.appending(path: "LocalMLXTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalConversationStore(rootURL: root.appending(path: "chats"))
        var dependencies = AppDependencies.isolated(in: root)
        dependencies.automaticWebSearch = { true }
        let allowed = LocalChatViewModel(conversationStore: store, dependencies: dependencies)
        allowed.isMCPToolsEnabled = true
        allowed.availableMCPTools = [Self.tool]
        allowed.activeToolWorkspaceID = UUID()
        allowed.activeToolWorkspaceName = "Notes"
        #expect(allowed.offersWebSearchTool)
        #expect(allowed.callableTools.contains(Self.tool))
        #expect(allowed.callableWorkspace?.name == "Notes")

        var forbidding = AgentProfile()
        forbidding.allowedTools = []
        dependencies.agentProfile = { [forbidding] in forbidding }
        let blocked = LocalChatViewModel(conversationStore: store, dependencies: dependencies)
        blocked.isMCPToolsEnabled = true
        blocked.availableMCPTools = [Self.tool]
        blocked.activeToolWorkspaceID = UUID()
        blocked.activeToolWorkspaceName = "Notes"
        #expect(!blocked.offersWebSearchTool)
        #expect(!blocked.callableTools.contains(Self.tool))
        #expect(blocked.callableWorkspace == nil)
    }

    private static let tool = LocalMCPToolDescriptor(
        serverID: UUID(), serverName: "Files", name: "read", description: "Reads a file",
        requiresExplicitConfirmation: true
    )
}
