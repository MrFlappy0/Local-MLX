import Foundation

nonisolated struct ChatMessageVersion: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    var content: String
    var reasoningContent: String?
    var generationMetrics: GenerationMetrics?
    let createdAt: Date

    init(
        id: UUID = UUID(),
        content: String,
        reasoningContent: String? = nil,
        generationMetrics: GenerationMetrics? = nil,
        createdAt: Date = .now
    ) {
        self.id = id
        self.content = content
        self.reasoningContent = reasoningContent
        self.generationMetrics = generationMetrics
        self.createdAt = createdAt
    }
}

nonisolated struct ChatMessage: Codable, Equatable, Identifiable, Sendable {
    enum Role: String, Codable, Sendable {
        case user
        case assistant
    }

    let id: UUID
    let role: Role
    var content: String
    /// Reasoning / thinking trace emitted before or alongside the answer when supported by the model.
    var reasoningContent: String?
    /// Full text sent to MLX, including bounded local document context.
    /// The visible message remains the user's original prompt.
    var modelPrompt: String?
    /// Extracted source material is retained locally so history can be restored and exported.
    var attachments: [DocumentAttachment]?
    /// Exact excerpts passed to MLX, retained for source links in the generated response.
    var sourceSegments: [DocumentTextSegment]?
    /// Web pages given to the model with this prompt. Absent when the web was not searched.
    var webSources: [WebSource]?
    /// The words searched for. Absent when a linked page was read instead.
    var webQuery: String?
    var generationMetrics: GenerationMetrics?
    var modelName: String?
    var versions: [ChatMessageVersion]?
    var activeVersionIndex: Int?

    var versionCount: Int {
        max(versions?.count ?? 1, 1)
    }

    var currentVersionNumber: Int {
        guard let versions, !versions.isEmpty else { return 1 }
        let idx = activeVersionIndex ?? (versions.count - 1)
        return min(max(idx + 1, 1), versions.count)
    }

    init(
        id: UUID,
        role: Role,
        content: String,
        reasoningContent: String? = nil,
        modelPrompt: String? = nil,
        attachments: [DocumentAttachment]? = nil,
        sourceSegments: [DocumentTextSegment]? = nil,
        generationMetrics: GenerationMetrics? = nil,
        modelName: String? = nil,
        versions: [ChatMessageVersion]? = nil,
        activeVersionIndex: Int? = nil
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.reasoningContent = reasoningContent
        self.modelPrompt = modelPrompt
        self.attachments = attachments
        self.sourceSegments = sourceSegments
        self.generationMetrics = generationMetrics
        self.modelName = modelName
        self.versions = versions
        self.activeVersionIndex = activeVersionIndex
    }
}
