import Foundation

/// The stores the app shares, gathered in one place and handed down from the coordinator,
/// so a test or a preview can swap all of them for throwaway copies.
struct AppDependencies {
    var skillStore: LocalSkillStore
    var documentStore: LocalDocumentWorkspaceStore
    var promptStore: CustomPromptLibraryStore
    var benchmarkHistoryStore: BenchmarkHistoryStore
    var memoryStore: LocalMemoryStore
    var mcpClient: any LocalMCPServing
    var webSearch: any WebSearching
    /// Whether the user lets the model decide to search.
    var automaticWebSearch: @Sendable () -> Bool
    /// The assistant the person set up, read for each reply.
    var agentProfile: @Sendable () -> AgentProfile
    /// Why the downloaded model in a folder must not be loaded, if it must not.
    var loadRefusal: (URL) -> String?

    /// The copies holding the user's data.
    static var live: AppDependencies {
        AppDependencies(
            skillStore: .shared,
            documentStore: .shared,
            promptStore: .shared,
            benchmarkHistoryStore: .shared,
            memoryStore: .shared,
            mcpClient: LocalMCPClientService.shared,
            webSearch: WebSearchClient(),
            automaticWebSearch: { ContentPolicy.searchesWebAutomatically() },
            agentProfile: { AgentProfile.saved() },
            loadRefusal: { ModelLoadingGuardrail.refusal(forModelAt: $0) }
        )
    }

    /// Stores that read and write only under `root`. The MCP client stays the shared one:
    /// it acts only on a tool the user approved. No load is refused, so a scripted engine
    /// also runs on the simulator; the real engine still checks for Metal itself.
    static func isolated(in root: URL) -> AppDependencies {
        AppDependencies(
            skillStore: LocalSkillStore(rootURL: root.appending(path: "skills")),
            documentStore: LocalDocumentWorkspaceStore(rootURL: root.appending(path: "documents")),
            promptStore: CustomPromptLibraryStore(fileURL: root.appending(path: "prompts.json")),
            benchmarkHistoryStore: BenchmarkHistoryStore(customFileURL: root.appending(path: "benchmarks.json")),
            memoryStore: LocalMemoryStore(fileURL: root.appending(path: "memory.json")),
            mcpClient: LocalMCPClientService.shared,
            webSearch: WebSearchClient(),
            automaticWebSearch: { false },
            agentProfile: { AgentProfile() },
            loadRefusal: { _ in nil }
        )
    }
}
