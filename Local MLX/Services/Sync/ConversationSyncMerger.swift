import CryptoKit
import Foundation

nonisolated struct ConversationMergeResult: Equatable, Sendable {
    let merged: [LocalConversation]
    let updatedFromRemote: [LocalConversation]
    let toUploadToRemote: [LocalConversation]
    let conflictCopies: [LocalConversation]
}

nonisolated enum ConversationSyncMerger {
    /// Merges by conversation UUID, preserving genuine divergent edits as deterministic conflict copies
    /// while fast-forwarding clean linear continuations.
    static func merge(
        local: [LocalConversation],
        remote: [LocalConversation]
    ) throws -> ConversationMergeResult {
        let localByID = Dictionary(local.map { ($0.id, $0) }, uniquingKeysWith: { first, second in
            first.updatedAt >= second.updatedAt ? first : second
        })
        let remoteByID = Dictionary(remote.map { ($0.id, $0) }, uniquingKeysWith: { first, second in
            first.updatedAt >= second.updatedAt ? first : second
        })

        let allIDs = Set(localByID.keys).union(remoteByID.keys)
        var merged: [LocalConversation] = []
        var updatedFromRemote: [LocalConversation] = []
        var toUploadToRemote: [LocalConversation] = []
        var conflictCopiesByID: [UUID: LocalConversation] = [:]

        for id in allIDs {
            switch (localByID[id], remoteByID[id]) {
            case (.some(let localItem), .some(let remoteItem)):
                var localContent = localItem
                localContent.updatedAt = remoteItem.updatedAt
                let localContentData = try stableData(for: localContent)
                let remoteContentData = try stableData(for: remoteItem)
                let hasDivergentContent = localContentData != remoteContentData
                let timestampDelta = localItem.updatedAt.timeIntervalSince(remoteItem.updatedAt)
                let timestampsEssentiallyEqual = abs(timestampDelta) < 0.001
                let localWins: Bool

                if timestampsEssentiallyEqual, hasDivergentContent {
                    let localData = try stableData(for: localItem)
                    let remoteData = try stableData(for: remoteItem)
                    localWins = !localData.lexicographicallyPrecedes(remoteData)
                } else {
                    localWins = timestampDelta >= -0.001 && (localItem.updatedAt >= remoteItem.updatedAt || timestampsEssentiallyEqual)
                }

                let winningVersion = localWins ? localItem : remoteItem
                let losingVersion = localWins ? remoteItem : localItem
                let isCleanProgression = try isCleanFastForward(from: losingVersion, to: winningVersion)

                if hasDivergentContent && !isCleanProgression {
                    let conflictCopy = try makeConflictCopy(
                        of: losingVersion,
                        originalID: losingVersion.syncConflictOriginalID ?? id
                    )
                    conflictCopiesByID[conflictCopy.id] = conflictCopy
                    merged.append(conflictCopy)
                }

                if localWins {
                    merged.append(localItem)
                    if (!timestampsEssentiallyEqual && timestampDelta > 0) || (timestampsEssentiallyEqual && hasDivergentContent) {
                        toUploadToRemote.append(localItem)
                    }
                } else {
                    merged.append(remoteItem)
                    updatedFromRemote.append(remoteItem)
                }
            case (.some(let localItem), .none):
                merged.append(localItem)
                toUploadToRemote.append(localItem)
            case (.none, .some(let remoteItem)):
                merged.append(remoteItem)
                updatedFromRemote.append(remoteItem)
            case (.none, .none):
                break
            }
        }

        merged.sort {
            if $0.updatedAt != $1.updatedAt {
                return $0.updatedAt > $1.updatedAt
            }
            return $0.id.uuidString < $1.id.uuidString
        }
        return ConversationMergeResult(
            merged: merged,
            updatedFromRemote: updatedFromRemote,
            toUploadToRemote: toUploadToRemote,
            conflictCopies: conflictCopiesByID.values.sorted { $0.id.uuidString < $1.id.uuidString }
        )
    }

    private static func isCleanFastForward(from older: LocalConversation, to newer: LocalConversation) throws -> Bool {
        // Same transcript and instruction: only settings differ, so the newer ones win and no
        // second chat appears.
        if older.messages == newer.messages, older.systemInstruction == newer.systemInstruction {
            return true
        }
        guard newer.updatedAt > older.updatedAt,
              older.syncConflictOriginalID == nil,
              newer.syncConflictOriginalID == nil,
              older.systemInstruction == newer.systemInstruction || (older.systemInstruction ?? "").isEmpty,
              older.messages.count <= newer.messages.count
        else {
            return false
        }
        let prefix = Array(newer.messages.prefix(older.messages.count))
        if prefix == older.messages {
            return true
        }
        let encoder = iCloudConversationSyncService.makeEncoder()
        return try encoder.encode(prefix) == encoder.encode(older.messages)
    }

    private static func stableData(for conversation: LocalConversation) throws -> Data {
        let encoder = iCloudConversationSyncService.makeEncoder(prettyPrinted: false)
        return try encoder.encode(conversation)
    }

    static func makeConflictCopy(
        of conversation: LocalConversation,
        originalID: UUID
    ) throws -> LocalConversation {
        let digest = SHA256.hash(data: try stableData(for: conversation))
        var bytes = Array(digest.prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        let copyID = UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))

        return LocalConversation(
            id: copyID,
            title: conversation.title,
            createdAt: conversation.createdAt,
            updatedAt: conversation.updatedAt,
            modelID: conversation.modelID,
            modelName: conversation.modelName,
            systemInstruction: conversation.systemInstruction,
            isPinned: conversation.isPinned,
            isArchived: conversation.isArchived,
            projectName: conversation.projectName,
            activeSkillIDs: conversation.activeSkillIDs,
            syncConflictOriginalID: originalID,
            messages: conversation.messages
        )
    }
}
