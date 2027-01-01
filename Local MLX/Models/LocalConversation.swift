import Foundation

nonisolated struct LocalConversation: Codable, Equatable, Identifiable, Sendable {
    static let untitledTitle = String(localized: "New Conversation")

    let id: UUID
    let createdAt: Date
    var updatedAt: Date
    var title: String
    var modelID: UUID?
    var modelName: String?
    var systemInstruction: String?
    var isPinned: Bool?
    var isArchived: Bool?
    var projectName: String?
    var activeSkillIDs: [UUID]?
    var syncConflictOriginalID: UUID?
    var messages: [ChatMessage]
    /// Set in iCloud files only, and removed before a chat is saved here: since when its project
    /// has kept its own memory, so that it is known no later than the chat itself.
    var ownMemorySince: Date?

    var pinned: Bool {
        isPinned == true
    }

    var archived: Bool {
        isArchived == true
    }

    var normalizedProjectName: String? {
        let trimmed = projectName?.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed?.isEmpty == false ? trimmed : nil
    }

    init(
        id: UUID = UUID(),
        title: String? = nil,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        modelID: UUID? = nil,
        modelName: String? = nil,
        systemInstruction: String? = nil,
        isPinned: Bool? = nil,
        isArchived: Bool? = nil,
        projectName: String? = nil,
        activeSkillIDs: [UUID]? = nil,
        syncConflictOriginalID: UUID? = nil,
        messages: [ChatMessage] = []
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.title = title ?? Self.suggestedTitle(from: messages)
        self.modelID = modelID
        self.modelName = modelName
        self.systemInstruction = systemInstruction
        self.isPinned = isPinned
        self.isArchived = isArchived
        let trimmedProject = projectName?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.projectName = trimmedProject?.isEmpty == false ? trimmedProject : nil
        self.activeSkillIDs = activeSkillIDs?.isEmpty == false ? activeSkillIDs : nil
        self.syncConflictOriginalID = syncConflictOriginalID
        self.messages = messages
    }

    /// True while the title is still the automatic one, meaning the user has not renamed the chat.
    var hasPlaceholderTitle: Bool {
        title == Self.untitledTitle || title == Self.suggestedTitle(from: messages)
    }

    var preview: String {
        messages.reversed().first(where: { !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })?.content
            ?? localizedString("No messages yet")
    }

    static func suggestedTitle(from messages: [ChatMessage]) -> String {
        guard let firstPrompt = messages.first(where: { $0.role == .user })?.content else {
            return untitledTitle
        }

        let normalizedPrompt = firstPrompt
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        guard !normalizedPrompt.isEmpty else { return untitledTitle }

        let titleLimit = 64
        guard normalizedPrompt.count > titleLimit else { return normalizedPrompt }
        return String(normalizedPrompt.prefix(titleLimit)).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }
}
