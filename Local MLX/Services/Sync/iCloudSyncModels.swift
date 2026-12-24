import Foundation

nonisolated enum iCloudSyncAvailability: Equatable, Sendable {
    case available
    case signedOut
    case containerUnavailable
}

nonisolated struct iCloudSyncSummary: Equatable, Sendable {
    let importedCount: Int
    let uploadedCount: Int
    let deletedCount: Int
    let conflictCopyCount: Int
    let syncedAt: Date
    /// Conversations present on this device after the merge.
    var conversationCount = 0

    init(
        importedCount: Int,
        uploadedCount: Int,
        deletedCount: Int = 0,
        conflictCopyCount: Int = 0,
        syncedAt: Date
    ) {
        self.importedCount = importedCount
        self.uploadedCount = uploadedCount
        self.deletedCount = deletedCount
        self.conflictCopyCount = conflictCopyCount
        self.syncedAt = syncedAt
    }
}

enum iCloudSyncError: LocalizedError, Sendable {
    case signedOut
    case containerUnavailable
    case remoteConversationsDownloading
    case remoteConversationUnreadable
    case remoteMetadataUnreadable

    var errorDescription: String? {
        switch self {
        case .signedOut:
            localizedString("Sign in to iCloud in System Settings to synchronize conversations across devices.")
        case .containerUnavailable:
            localizedString("iCloud Drive container is not available on this build or Apple Account. Sign in to iCloud and ensure the iCloud capability is enabled in Xcode.")
        case .remoteConversationsDownloading:
            localizedString("iCloud is still downloading conversations. Try syncing again in a moment.")
        case .remoteConversationUnreadable:
            localizedString("A conversation in iCloud could not be read. Sync stopped to protect your data.")
        case .remoteMetadataUnreadable:
            localizedString("iCloud sync metadata could not be read. Sync stopped to prevent overwriting deleted or shared items.")
        }
    }
}

nonisolated struct iCloudTombstoneDocument: Codable, Sendable {
    let schemaVersion: Int
    var deletedAtByID: [UUID: Date]

    static let currentSchemaVersion = 1
}

nonisolated struct iCloudPromptSyncDocument: Codable, Sendable {
    let schemaVersion: Int
    let prompts: [CustomSystemPrompt]
    var deleted: [String: Date]?

    static let currentSchemaVersion = 1
}

/// Non-sensitive user preferences safe to synchronize via private iCloud Drive.
/// Excludes model weights, GPU caches, API keys, MCP secrets, and device-specific performance profiles.
nonisolated struct iCloudSyncedPreferences: Codable, Equatable, Sendable {
    let schemaVersion: Int
    var updatedAt: Date
    var appearance: String
    var interfaceLanguage: String
    var enableThinking: Bool
    var autoUnloadIntervalSeconds: Int

    static let currentSchemaVersion = 1

    init(
        schemaVersion: Int = Self.currentSchemaVersion,
        updatedAt: Date = .now,
        appearance: String,
        interfaceLanguage: String,
        enableThinking: Bool,
        autoUnloadIntervalSeconds: Int
    ) {
        self.schemaVersion = schemaVersion
        self.updatedAt = updatedAt
        self.appearance = appearance
        self.interfaceLanguage = interfaceLanguage
        self.enableThinking = enableThinking
        self.autoUnloadIntervalSeconds = autoUnloadIntervalSeconds
    }
}

nonisolated struct iCloudSkillSyncDocument: Codable, Sendable {
    let schemaVersion: Int
    let skills: [LocalSkill]
    var deleted: [String: Date]?

    static let currentSchemaVersion = 1
}
