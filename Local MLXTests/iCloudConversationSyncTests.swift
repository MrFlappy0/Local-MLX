import Foundation
import Testing
@testable import Local_MLX

@Suite("iCloud conversation sync")
struct iCloudConversationSyncTests {
    @Test("merges local and remote conversations non-destructively by updatedAt")
    func mergesByNewestTimestamp() {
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

        let result = ConversationSyncMerger.merge(
            local: [localShared, localOnly],
            remote: [remoteShared, remoteOnly]
        )

        #expect(result.merged.count == 3)
        #expect(result.updatedFromRemote.map(\.id).contains(sharedID))
        #expect(result.updatedFromRemote.map(\.id).contains(remoteOnlyID))
        #expect(result.toUploadToRemote.map(\.id) == [localOnlyID])
        #expect(result.merged.first(where: { $0.id == sharedID })?.title == "Titre mis à jour")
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
}
