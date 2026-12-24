import Foundation

nonisolated struct DocumentWorkspace: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    var name: String
    let createdAt: Date
    var updatedAt: Date
    var documents: [DocumentWorkspaceDocument]

    init(
        id: UUID = UUID(),
        name: String,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        documents: [DocumentWorkspaceDocument] = []
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.documents = documents
    }
}

nonisolated struct DocumentWorkspaceDocument: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let fileName: String
    let format: DocumentAttachmentFormat
    let addedAt: Date
    let segments: [DocumentTextSegment]
    let isTruncated: Bool

    init(
        id: UUID = UUID(),
        fileName: String,
        format: DocumentAttachmentFormat,
        addedAt: Date = .now,
        segments: [DocumentTextSegment],
        isTruncated: Bool
    ) {
        self.id = id
        self.fileName = fileName
        self.format = format
        self.addedAt = addedAt
        self.segments = segments
        self.isTruncated = isTruncated
    }

    init(attachment: DocumentAttachment) {
        self.init(
            id: attachment.id,
            fileName: attachment.fileName,
            format: attachment.format,
            segments: attachment.segments,
            isTruncated: attachment.isTruncated
        )
    }

    var attachment: DocumentAttachment {
        DocumentAttachment(
            id: id,
            fileName: fileName,
            format: format,
            segments: segments,
            isTruncated: isTruncated
        )
    }
}

nonisolated struct DocumentWorkspaceSearchHit: Equatable, Identifiable, Sendable {
    let workspaceID: UUID
    let documentID: UUID
    let fileName: String
    let format: DocumentAttachmentFormat
    let segment: DocumentTextSegment
    let isTruncated: Bool
    let relevanceScore: Double

    var id: String { "\(documentID.uuidString)-\(segment.id.uuidString)" }
    var sourceLabel: String { segment.source.displayLabel }
}

nonisolated enum DocumentWorkspaceError: Error, LocalizedError, Equatable, Sendable {
    case emptyName
    case nameTooLong
    case noFilesSelected
    case importLimitReached(Int)
    case documentLimitReached(Int)
    case workspaceLimitReached(Int)
    case workspaceNotFound
    case workspaceTooLarge
    case storageUnavailable
    case invalidWorkspaceArchive(String)

    var errorDescription: String? {
        switch self {
        case .emptyName:
            localizedString("Enter a name for this document workspace.")
        case .nameTooLong:
            localizedString("Workspace names can contain up to 80 characters.")
        case .noFilesSelected:
            localizedString("Choose at least one document to add.")
        case .importLimitReached(let limit):
            localizedString("Add up to \(limit) files at a time.")
        case .documentLimitReached(let limit):
            localizedString("A workspace can contain up to \(limit) documents.")
        case .workspaceLimitReached(let limit):
            localizedString("You can create up to \(limit) document workspaces.")
        case .workspaceNotFound:
            localizedString("This document workspace could not be found.")
        case .workspaceTooLarge:
            localizedString("This workspace is too large to save safely.")
        case .storageUnavailable:
            localizedString("Local document workspace storage is unavailable.")
        case .invalidWorkspaceArchive(let name):
            localizedString("The saved workspace \(name) is invalid. Its file was left untouched.")
        }
    }
}
