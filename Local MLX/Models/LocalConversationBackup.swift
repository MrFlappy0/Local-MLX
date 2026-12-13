import Foundation

nonisolated struct LocalConversationBackupArchive: Codable, Sendable {
    static let formatIdentifier = "local-mlx-conversations"
    static let currentVersion = 1

    let format: String
    let version: Int
    let exportedAt: Date
    let conversations: [LocalConversation]

    init(conversations: [LocalConversation], exportedAt: Date = .now) {
        format = Self.formatIdentifier
        version = Self.currentVersion
        self.exportedAt = exportedAt
        self.conversations = conversations
    }
}

nonisolated struct LocalConversationBackupExport: Sendable {
    let data: Data
    let conversationCount: Int
    let quarantinedFileCount: Int
}

nonisolated struct LocalConversationBackupImport: Sendable {
    let importedCount: Int
    let skippedDuplicateCount: Int
    let reassignedIdentityCount: Int
}

nonisolated enum LocalConversationBackupError: LocalizedError, Sendable {
    case notARegularFile
    case fileTooLarge
    case invalidArchive
    case unsupportedVersion(Int)
    case tooManyConversations
    case invalidConversation
    case duplicateConversationIDs
    case couldNotCommitImport

    var errorDescription: String? {
        switch self {
        case .notARegularFile:
            String(localized: "Choose a regular JSON backup file.")
        case .fileTooLarge:
            String(localized: "This backup is larger than the supported 256 MB limit.")
        case .invalidArchive:
            String(localized: "This file is not a valid Local MLX conversation backup.")
        case .unsupportedVersion(let version):
            String(localized: "This backup version (\(version)) is not supported by this version of Local MLX.")
        case .tooManyConversations:
            String(localized: "This backup contains more conversations than Local MLX can restore at once.")
        case .invalidConversation:
            String(localized: "This backup contains a conversation with invalid or incomplete data.")
        case .duplicateConversationIDs:
            String(localized: "This backup contains duplicate conversation identifiers and cannot be restored safely.")
        case .couldNotCommitImport:
            String(localized: "Local MLX couldn't finish restoring the backup. Existing conversations were kept.")
        }
    }
}
