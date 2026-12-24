import Foundation
import Testing
@testable import Local_MLX

@Suite("iCloud conversation sync")
struct iCloudConversationSyncTests {
    @Test("merges local and remote conversations non-destructively by updatedAt")
    func mergesByNewestTimestamp() throws {
        let sharedID = UUID()
        let localOnlyID = UUID()
        let remoteOnlyID = UUID()

        let olderDate = Date(timeIntervalSince1970: 1_000)
        let newerDate = Date(timeIntervalSince1970: 2_000)

        let localShared = LocalConversation(
            id: sharedID,
            title: "Ancien titre",
            createdAt: olderDate,
            updatedAt: olderDate,
            messages: [ChatMessage(id: UUID(), role: .user, content: "Salut")]
        )
        let remoteShared = LocalConversation(
            id: sharedID,
            title: "Titre mis à jour",
            createdAt: olderDate,
            updatedAt: newerDate,
            messages: [
                ChatMessage(id: UUID(), role: .user, content: "Salut"),
                ChatMessage(id: UUID(), role: .assistant, content: "Bonjour !")
            ]
        )
        let localOnly = LocalConversation(
            id: localOnlyID,
            title: "Sur Mac uniquement",
            createdAt: newerDate,
            updatedAt: newerDate,
            messages: [ChatMessage(id: UUID(), role: .user, content: "Test Mac")]
        )
        let remoteOnly = LocalConversation(
            id: remoteOnlyID,
            title: "Sur iPhone uniquement",
            createdAt: olderDate,
            updatedAt: olderDate,
            messages: [ChatMessage(id: UUID(), role: .user, content: "Test iPhone")]
        )

        let result = try ConversationSyncMerger.merge(
            local: [localShared, localOnly],
            remote: [remoteShared, remoteOnly]
        )

        #expect(result.merged.count == 4)
        #expect(result.updatedFromRemote.map(\.id).contains(sharedID))
        #expect(result.updatedFromRemote.map(\.id).contains(remoteOnlyID))
        #expect(result.toUploadToRemote.map(\.id) == [localOnlyID])
        #expect(result.merged.first(where: { $0.id == sharedID })?.title == "Titre mis à jour")
    }

    @Test("preserves both edits for equal-timestamp conflicts deterministically")
    func preservesEqualTimestampConflict() throws {
        let conversationID = UUID()
        let timestamp = Date(timeIntervalSince1970: 3_000)
        let local = LocalConversation(
            id: conversationID,
            title: "Local edit",
            createdAt: timestamp,
            updatedAt: timestamp,
            messages: [ChatMessage(id: UUID(), role: .user, content: "Local version")]
        )
        let remote = LocalConversation(
            id: conversationID,
            title: "Remote edit",
            createdAt: timestamp,
            updatedAt: timestamp,
            messages: [ChatMessage(id: UUID(), role: .user, content: "Remote version")]
        )

        let first = try ConversationSyncMerger.merge(local: [local], remote: [remote])
        let reversed = try ConversationSyncMerger.merge(local: [remote], remote: [local])

        #expect(first.merged.first(where: { $0.id == conversationID }) == reversed.merged.first(where: { $0.id == conversationID }))
        #expect(first.conflictCopies == reversed.conflictCopies)
        #expect(first.conflictCopies.count == 1)
        #expect(first.conflictCopies.first?.syncConflictOriginalID == conversationID)
        #expect(first.merged.count == 2)
    }

    @Test("synchronizes isolated local and remote folders")
    func syncsIsolatedDirectories() async throws {
        let baseDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("iCloudSyncTest-\(UUID().uuidString)", isDirectory: true)
        let localDir = baseDir.appendingPathComponent("Local", isDirectory: true)
        let remoteDir = baseDir.appendingPathComponent("Remote", isDirectory: true)
        try FileManager.default.createDirectory(at: localDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: remoteDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: baseDir) }

        let localStore = LocalConversationStore(rootURL: localDir)
        let syncService = iCloudConversationSyncService(remoteDirectory: remoteDir)

        let macConv = LocalConversation(
            title: "Note Mac",
            messages: [ChatMessage(id: UUID(), role: .user, content: "Bonjour depuis Mac")]
        )
        _ = try await localStore.save(macConv)

        let iphoneConv = LocalConversation(
            title: "Note iPhone",
            messages: [ChatMessage(id: UUID(), role: .user, content: "Bonjour depuis iPhone")]
        )
        try await syncService.pushConversation(iphoneConv)

        let summary = try await syncService.sync(with: localStore)
        #expect(summary.importedCount == 1)
        #expect(summary.uploadedCount == 1)

        let afterLocal = try await localStore.load().conversations
        #expect(afterLocal.count == 2)
        #expect(afterLocal.contains(where: { $0.id == iphoneConv.id }))
        #expect(afterLocal.contains(where: { $0.id == macConv.id }))
    }

    @Test("honors legacy and versioned tombstones and merges custom prompts across devices")
    func tombstonesAndCustomPromptSync() async throws {
        let baseDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("iCloudSyncAdvanced-\(UUID().uuidString)", isDirectory: true)
        let localDir = baseDir.appendingPathComponent("Local", isDirectory: true)
        let remoteDir = baseDir.appendingPathComponent("Remote", isDirectory: true)
        try FileManager.default.createDirectory(at: localDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: remoteDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: baseDir) }

        let localStore = LocalConversationStore(rootURL: localDir)
        let syncService = iCloudConversationSyncService(remoteDirectory: remoteDir)

        // 1. Legacy [UUID] deleted-ids.json prevents resurrection
        let legacyDeletedID = UUID()
        try JSONEncoder().encode([legacyDeletedID])
            .write(to: remoteDir.appendingPathComponent("deleted-ids.json"))
        let staleConv = LocalConversation(
            id: legacyDeletedID,
            title: "Stale",
            createdAt: Date(timeIntervalSince1970: 100),
            updatedAt: Date(timeIntervalSince1970: 100),
            messages: [ChatMessage(id: UUID(), role: .user, content: "old")]
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(staleConv)
            .write(to: remoteDir.appendingPathComponent("\(legacyDeletedID.uuidString).json"))

        _ = try await syncService.sync(with: localStore)
        #expect(try await localStore.load().conversations.isEmpty)

        // 2. Versioned tombstone recorded on delete prevents re-import
        let deletedConv = LocalConversation(
            title: "Will Delete",
            messages: [ChatMessage(id: UUID(), role: .user, content: "bye")]
        )
        try await syncService.pushConversation(deletedConv)
        try await syncService.deleteRemoteConversation(id: deletedConv.id)
        _ = try await syncService.sync(with: localStore)
        #expect(try await localStore.load().conversations.isEmpty)

        // 3. Custom prompt presets sync non-destructively
        let promptStoreA = CustomPromptLibraryStore(fileURL: baseDir.appendingPathComponent("prompts-a.json"))
        let promptStoreB = CustomPromptLibraryStore(fileURL: baseDir.appendingPathComponent("prompts-b.json"))
        _ = try await promptStoreA.add(title: "Code Audit", content: "Check concurrency.")
        _ = try await promptStoreB.add(title: "Writer", content: "Concise prose.")

        _ = try await syncService.syncCustomPrompts(with: promptStoreA)
        _ = try await syncService.syncCustomPrompts(with: promptStoreB)
        _ = try await syncService.syncCustomPrompts(with: promptStoreA)

        let promptsA = try await promptStoreA.prompts()
        let promptsB = try await promptStoreB.prompts()
        #expect(promptsA.count == 2)
        #expect(promptsB.count == 2)
        #expect(Set(promptsA.map(\.title)) == Set(["Code Audit", "Writer"]))
    }

    @Test("a deleted custom prompt does not come back from iCloud")
    func deletedPromptStaysDeleted() async throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("PromptTombstone-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let service = iCloudConversationSyncService(remoteDirectory: base.appendingPathComponent("remote"))
        let first = CustomPromptLibraryStore(fileURL: base.appendingPathComponent("a.json"))
        let second = CustomPromptLibraryStore(fileURL: base.appendingPathComponent("b.json"))
        let id = try #require(try await first.add(title: "Old", content: "Remove me.").first?.id)
        _ = try await service.syncCustomPrompts(with: first)
        _ = try await service.syncCustomPrompts(with: second)

        _ = try await first.delete(id: id)
        _ = try await service.syncCustomPrompts(with: first)
        _ = try await service.syncCustomPrompts(with: second)
        _ = try await service.syncCustomPrompts(with: first)

        #expect(try await first.prompts().isEmpty)
        #expect(try await second.prompts().isEmpty)
    }

    @Test("does not resurrect a tombstoned deterministic conflict copy")
    func doesNotResurrectTombstonedConflictCopy() async throws {
        let baseDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("iCloudSyncTombstonedConflict-\(UUID().uuidString)", isDirectory: true)
        let localDir = baseDir.appendingPathComponent("Local", isDirectory: true)
        let remoteDir = baseDir.appendingPathComponent("Remote", isDirectory: true)
        try FileManager.default.createDirectory(at: localDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: remoteDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: baseDir) }

        let conversationID = UUID()
        let originalDate = Date(timeIntervalSince1970: 1_000)
        let localVersion = LocalConversation(
            id: conversationID,
            title: "Older local version",
            createdAt: originalDate,
            updatedAt: originalDate,
            messages: [ChatMessage(id: UUID(), role: .user, content: "Local edit")]
        )
        let remoteVersion = LocalConversation(
            id: conversationID,
            title: "Newer remote version",
            createdAt: originalDate,
            updatedAt: Date(timeIntervalSince1970: 2_000),
            messages: [ChatMessage(id: UUID(), role: .user, content: "Remote edit")]
        )
        let conflictCopyID = try #require(
            ConversationSyncMerger.merge(local: [localVersion], remote: [remoteVersion])
                .conflictCopies.first?.id
        )
        let localStore = LocalConversationStore(rootURL: localDir)
        let syncService = iCloudConversationSyncService(remoteDirectory: remoteDir)
        try await localStore.save(localVersion, preserveTimestamp: true)
        try await syncService.pushConversation(remoteVersion)
        try await syncService.deleteRemoteConversation(id: conflictCopyID)

        _ = try await syncService.sync(with: localStore)

        #expect(try await localStore.load().conversations.allSatisfy { $0.id != conflictCopyID })
        #expect(!FileManager.default.fileExists(
            atPath: remoteDir.appendingPathComponent("\(conflictCopyID.uuidString).json").path
        ))
    }

    @Test("does not remove a remote conversation when its tombstone cannot be saved")
    func preservesRemoteConversationWhenTombstoneWriteFails() async throws {
        let remoteDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("iCloudSyncDeleteFailure-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: remoteDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: remoteDir) }

        let conversation = LocalConversation(
            title: "Keep until delete sync is durable",
            messages: [ChatMessage(id: UUID(), role: .user, content: "Keep")]
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let conversationURL = remoteDir.appendingPathComponent("\(conversation.id.uuidString).json")
        try encoder.encode(conversation).write(to: conversationURL)
        try FileManager.default.createDirectory(
            at: remoteDir.appendingPathComponent("deleted-ids.json", isDirectory: true),
            withIntermediateDirectories: false
        )

        let syncService = iCloudConversationSyncService(remoteDirectory: remoteDir)
        await #expect(throws: Error.self) {
            try await syncService.deleteRemoteConversation(id: conversation.id)
        }
        #expect(FileManager.default.fileExists(atPath: conversationURL.path))
    }

    @Test("does not upload local conversations while a remote placeholder is downloading")
    func doesNotUploadWhileRemoteConversationIsDownloading() async throws {
        let baseDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("iCloudSyncPendingDownload-\(UUID().uuidString)", isDirectory: true)
        let localDir = baseDir.appendingPathComponent("Local", isDirectory: true)
        let remoteDir = baseDir.appendingPathComponent("Remote", isDirectory: true)
        try FileManager.default.createDirectory(at: localDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: remoteDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: baseDir) }

        let conversation = LocalConversation(
            id: UUID(),
            title: "Keep local until remote is ready",
            createdAt: Date(timeIntervalSince1970: 1_000),
            updatedAt: Date(timeIntervalSince1970: 1_000),
            messages: [ChatMessage(id: UUID(), role: .user, content: "Local copy")]
        )
        let localStore = LocalConversationStore(rootURL: localDir)
        try await localStore.save(conversation, preserveTimestamp: true)
        let placeholderURL = remoteDir.appendingPathComponent("\(conversation.id.uuidString).json.icloud")
        try Data().write(to: placeholderURL)

        let syncService = iCloudConversationSyncService(remoteDirectory: remoteDir)
        await #expect(throws: Error.self) {
            try await syncService.sync(with: localStore)
        }

        #expect(FileManager.default.fileExists(atPath: placeholderURL.path))
        #expect(!FileManager.default.fileExists(
            atPath: remoteDir.appendingPathComponent("\(conversation.id.uuidString).json").path
        ))
        #expect(try await localStore.load().conversations == [conversation])
    }

    @Test("does not overwrite an unreadable remote conversation")
    func doesNotOverwriteUnreadableRemoteConversation() async throws {
        let baseDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("iCloudSyncUnreadableRemote-\(UUID().uuidString)", isDirectory: true)
        let localDir = baseDir.appendingPathComponent("Local", isDirectory: true)
        let remoteDir = baseDir.appendingPathComponent("Remote", isDirectory: true)
        try FileManager.default.createDirectory(at: localDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: remoteDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: baseDir) }

        let conversation = LocalConversation(
            id: UUID(),
            title: "Keep local until remote can be read",
            createdAt: Date(timeIntervalSince1970: 1_000),
            updatedAt: Date(timeIntervalSince1970: 1_000),
            messages: [ChatMessage(id: UUID(), role: .user, content: "Local copy")]
        )
        let localStore = LocalConversationStore(rootURL: localDir)
        try await localStore.save(conversation, preserveTimestamp: true)
        let remoteURL = remoteDir.appendingPathComponent("\(conversation.id.uuidString).json")
        let unreadableData = Data("{invalid".utf8)
        try unreadableData.write(to: remoteURL)

        let syncService = iCloudConversationSyncService(remoteDirectory: remoteDir)
        await #expect(throws: Error.self) {
            try await syncService.sync(with: localStore)
        }

        #expect(try Data(contentsOf: remoteURL) == unreadableData)
        #expect(try await localStore.load().conversations == [conversation])
    }

    @Test("resolves conflicting multi-device edits and syncs non-sensitive preferences")
    func multiDeviceConflictAndPreferencesSync() async throws {
        let baseDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("iCloudSyncMultiDevice-\(UUID().uuidString)", isDirectory: true)
        let localDirA = baseDir.appendingPathComponent("DeviceA", isDirectory: true)
        let localDirB = baseDir.appendingPathComponent("DeviceB", isDirectory: true)
        let remoteDir = baseDir.appendingPathComponent("iCloud", isDirectory: true)
        try FileManager.default.createDirectory(at: localDirA, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: localDirB, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: remoteDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: baseDir) }

        let storeA = LocalConversationStore(rootURL: localDirA)
        let storeB = LocalConversationStore(rootURL: localDirB)
        let syncA = iCloudConversationSyncService(remoteDirectory: remoteDir)
        let syncB = iCloudConversationSyncService(remoteDirectory: remoteDir)

        let sharedID = UUID()
        let t1 = Date(timeIntervalSince1970: 5_000)
        let t2 = Date(timeIntervalSince1970: 6_000)

        let convA = LocalConversation(
            id: sharedID,
            title: "Draft from Mac",
            createdAt: t1,
            updatedAt: t1,
            messages: [ChatMessage(id: UUID(), role: .user, content: "Hello")]
        )
        let convB = LocalConversation(
            id: sharedID,
            title: "Edited on iPhone",
            createdAt: t1,
            updatedAt: t2,
            messages: [
                ChatMessage(id: UUID(), role: .user, content: "Hello"),
                ChatMessage(id: UUID(), role: .assistant, content: "Updated reply")
            ]
        )

        _ = try await storeA.save(convA, preserveTimestamp: true)
        _ = try await storeB.save(convB, preserveTimestamp: true)

        _ = try await syncA.sync(with: storeA)
        _ = try await syncB.sync(with: storeB)
        _ = try await syncA.sync(with: storeA)

        let finalA = try await storeA.load().conversations
        let finalB = try await storeB.load().conversations
        #expect(finalA.first(where: { $0.id == sharedID })?.title == "Edited on iPhone")
        #expect(finalB.first(where: { $0.id == sharedID })?.messages.count == 2)
        #expect(finalA.filter { $0.syncConflictOriginalID == sharedID }.count == 1)
        #expect(finalB.filter { $0.syncConflictOriginalID == sharedID }.count == 1)

        // Preferences sync: newer timestamp wins, older device adopts remote preferences
        let oldPrefs = iCloudSyncedPreferences(
            updatedAt: t1,
            appearance: "light",
            interfaceLanguage: "fr",
            enableThinking: false,
            autoUnloadIntervalSeconds: 900
        )
        let newPrefs = iCloudSyncedPreferences(
            updatedAt: t2,
            appearance: "dark",
            interfaceLanguage: "en",
            enableThinking: true,
            autoUnloadIntervalSeconds: 1_800
        )

        _ = try await syncB.syncPreferences(local: newPrefs)
        let resolvedA = try await syncA.syncPreferences(local: oldPrefs)
        #expect(resolvedA == newPrefs)

        // Ensure preferences.json is never mistaken for a conversation during conversation sync
        let afterPrefSync = try await syncA.sync(with: storeA)
        #expect(afterPrefSync.importedCount == 0)
    }

    @Test("fast-forwards clean linear continuation without creating a conflict copy, unless instructions diverged")
    func fastForwardsCleanLinearContinuationWithoutConflictCopy() throws {
        let convID = UUID()
        let msg1 = ChatMessage(id: UUID(), role: .user, content: "Hello")
        let msg2 = ChatMessage(id: UUID(), role: .assistant, content: "Hi there!")
        let t1 = Date(timeIntervalSince1970: 1_000)
        let t2 = Date(timeIntervalSince1970: 2_000)

        let older = LocalConversation(
            id: convID,
            title: "Greeting",
            createdAt: t1,
            updatedAt: t1,
            systemInstruction: nil,
            messages: [msg1]
        )
        let newer = LocalConversation(
            id: convID,
            title: "Greeting",
            createdAt: t1,
            updatedAt: t2,
            systemInstruction: nil,
            messages: [msg1, msg2]
        )

        let forward = try ConversationSyncMerger.merge(local: [older], remote: [newer])
        #expect(forward.conflictCopies.isEmpty)
        #expect(forward.merged == [newer])
        #expect(forward.updatedFromRemote == [newer])
        #expect(forward.toUploadToRemote.isEmpty)

        let reverse = try ConversationSyncMerger.merge(local: [newer], remote: [older])
        #expect(reverse.conflictCopies.isEmpty)
        #expect(reverse.merged == [newer])
        #expect(reverse.updatedFromRemote.isEmpty)
        #expect(reverse.toUploadToRemote == [newer])

        // Divergent custom instructions on the older version must still be preserved as a conflict copy.
        let olderWithCustomPrompt = LocalConversation(
            id: convID,
            title: "Greeting",
            createdAt: t1,
            updatedAt: t1,
            systemInstruction: "Be brief.",
            messages: [msg1]
        )
        let instructionConflict = try ConversationSyncMerger.merge(local: [olderWithCustomPrompt], remote: [newer])
        #expect(instructionConflict.conflictCopies.count == 1)
        #expect(instructionConflict.conflictCopies.first?.systemInstruction == "Be brief.")
    }

    @Test("propagates remote tombstone to older local copy while preserving newer local edits")
    func propagatesRemoteTombstoneToOlderLocalCopyAndPreservesNewerLocalEdit() async throws {
        let baseDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("iCloudSyncTombstoneProp-\(UUID().uuidString)", isDirectory: true)
        let localDir = baseDir.appendingPathComponent("Local", isDirectory: true)
        let remoteDir = baseDir.appendingPathComponent("Remote", isDirectory: true)
        try FileManager.default.createDirectory(at: localDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: remoteDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: baseDir) }

        let localStore = LocalConversationStore(rootURL: localDir)
        let syncService = iCloudConversationSyncService(remoteDirectory: remoteDir)

        let olderConv = LocalConversation(
            title: "Deleted on other device",
            createdAt: Date(timeIntervalSince1970: 1_000),
            updatedAt: Date(timeIntervalSince1970: 1_000),
            messages: [ChatMessage(id: UUID(), role: .user, content: "Old note")]
        )
        let newerLocalConv = LocalConversation(
            title: "Edited offline after delete",
            createdAt: Date(timeIntervalSince1970: 1_000),
            updatedAt: Date.now.addingTimeInterval(3_600),
            messages: [ChatMessage(id: UUID(), role: .user, content: "Fresh edit")]
        )

        try await localStore.save(olderConv, preserveTimestamp: true)
        try await localStore.save(newerLocalConv, preserveTimestamp: true)

        try await syncService.pushConversation(olderConv)
        try await syncService.deleteRemoteConversation(id: olderConv.id)
        try await syncService.deleteRemoteConversation(id: newerLocalConv.id)

        let summary = try await syncService.sync(with: localStore)
        #expect(summary.deletedCount == 1)
        #expect(summary.uploadedCount == 1)

        let surviving = try await localStore.load().conversations
        #expect(!surviving.contains(where: { $0.id == olderConv.id }))
        #expect(surviving.contains(where: { $0.id == newerLocalConv.id }))
    }

    @Test("fails safely when tombstone metadata is downloading or unreadable")
    func failsSafelyWhenTombstoneFileIsDownloadingOrCorrupt() async throws {
        let baseDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("iCloudSyncTombstoneGuard-\(UUID().uuidString)", isDirectory: true)
        let localDir = baseDir.appendingPathComponent("Local", isDirectory: true)
        let remoteDir = baseDir.appendingPathComponent("Remote", isDirectory: true)
        try FileManager.default.createDirectory(at: localDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: remoteDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: baseDir) }

        let localStore = LocalConversationStore(rootURL: localDir)
        let syncService = iCloudConversationSyncService(remoteDirectory: remoteDir)
        let conv = LocalConversation(
            title: "Protected local thread",
            messages: [ChatMessage(id: UUID(), role: .user, content: "Do not lose")]
        )
        try await localStore.save(conv, preserveTimestamp: true)

        let placeholderURL = remoteDir.appendingPathComponent(".deleted-ids.json.icloud")
        try Data().write(to: placeholderURL)

        var sawDownloadingError = false
        do {
            _ = try await syncService.sync(with: localStore)
        } catch iCloudSyncError.remoteConversationsDownloading {
            sawDownloadingError = true
        }
        #expect(sawDownloadingError)
        #expect(try await localStore.load().conversations.map(\.id) == [conv.id])

        try FileManager.default.removeItem(at: placeholderURL)
        let tombstonesURL = remoteDir.appendingPathComponent("deleted-ids.json")
        let corruptData = Data("{not-json".utf8)
        try corruptData.write(to: tombstonesURL)

        var sawMetadataError = false
        do {
            _ = try await syncService.sync(with: localStore)
        } catch iCloudSyncError.remoteMetadataUnreadable {
            sawMetadataError = true
        }
        #expect(sawMetadataError)
        #expect(try Data(contentsOf: tombstonesURL) == corruptData)
        #expect(try await localStore.load().conversations.map(\.id) == [conv.id])
    }

    @Test("prunes expired tombstones only when the remote conversation file is absent")
    func prunesExpiredTombstonesOnlyWhenRemoteFileIsAbsent() {
        let now = Date(timeIntervalSince1970: 200 * 86_400)
        let expiredAbsentID = UUID()
        let expiredExistingID = UUID()
        let recentAbsentID = UUID()
        let legacyID = UUID()

        let tombstones: [UUID: Date] = [
            expiredAbsentID: now.addingTimeInterval(-95 * 86_400),
            expiredExistingID: now.addingTimeInterval(-95 * 86_400),
            recentAbsentID: now.addingTimeInterval(-10 * 86_400),
            legacyID: .distantFuture,
        ]

        let pruned = iCloudConversationSyncService.prunedTombstones(
            tombstones,
            existingRemoteIDs: [expiredExistingID],
            now: now
        )

        #expect(pruned[expiredAbsentID] == nil)
        #expect(pruned[expiredExistingID] != nil)
        #expect(pruned[recentAbsentID] != nil)
        #expect(pruned[legacyID] == .distantFuture)
    }

    @Test("clears conflict copy marker cleanly without losing conversation data")
    func resolvesConflictCopyByClearingMarker() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("iCloudSyncResolveConflict-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = LocalConversationStore(rootURL: dir)
        let originalID = UUID()
        let copy = LocalConversation(
            title: "Branch Copy",
            syncConflictOriginalID: originalID,
            messages: [ChatMessage(id: UUID(), role: .user, content: "Kept edit")]
        )
        _ = try await store.save(copy)
        #expect(try await store.readConversation(id: copy.id)?.syncConflictOriginalID == originalID)

        let resolved = try await store.clearSyncConflictMarker(id: copy.id)
        #expect(resolved.syncConflictOriginalID == nil)
        #expect(resolved.messages.count == 1)

        let reloaded = try await store.readConversation(id: copy.id)
        #expect(reloaded?.syncConflictOriginalID == nil)
    }
}

@Suite("iCloud skill sync")
struct ICloudSkillSyncTests {
    @Test("a custom skill reaches the other device and its deletion follows")
    func skillsTravelAndStayDeleted() async throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("SkillSync-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let service = iCloudConversationSyncService(remoteDirectory: base.appendingPathComponent("remote"))
        let first = LocalSkillStore(rootURL: base.appendingPathComponent("a"))
        let second = LocalSkillStore(rootURL: base.appendingPathComponent("b"))
        let skill = LocalSkill(name: "Mine", summary: "Own rules", instructions: "Answer briefly.")

        _ = try await first.saveSkill(skill)
        _ = try await service.syncCustomSkills(with: first)
        #expect(try await service.syncCustomSkills(with: second))
        #expect(try await second.load().contains { $0.id == skill.id })
        // Nothing new: the second pass leaves the device alone.
        #expect(try await service.syncCustomSkills(with: second) == false)

        _ = try await first.deleteSkill(id: skill.id)
        _ = try await service.syncCustomSkills(with: first)
        #expect(try await service.syncCustomSkills(with: second))
        #expect(try await second.load().contains { $0.id == skill.id } == false)
        _ = try await service.syncCustomSkills(with: first)
        #expect(try await first.load().contains { $0.id == skill.id } == false)
    }

    @Test("built-in skills are never uploaded")
    func builtInsStayLocal() async throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("SkillSyncBuiltIn-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let store = LocalSkillStore(rootURL: base)

        let merge = try await store.mergeRemoteSkills(LocalSkillBuiltIns.all, remoteDeleted: [:])

        #expect(merge.skills.isEmpty)
        #expect(merge.needsUpload == false)
    }

    @Test("a device that never synced preferences does not overwrite those in iCloud")
    func firstPreferenceSyncAdoptsRemote() async throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreferenceAdopt-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let service = iCloudConversationSyncService(remoteDirectory: base)
        let never = Date(timeIntervalSince1970: 0)
        let first = iCloudSyncedPreferences(
            updatedAt: never, appearance: "dark", interfaceLanguage: "fr",
            enableThinking: true, autoUnloadIntervalSeconds: 600
        )
        var second = first
        second.appearance = "light"

        _ = try await service.syncPreferences(local: first)
        let resolved = try await service.syncPreferences(local: second)

        #expect(resolved.appearance == "dark")
    }
}
