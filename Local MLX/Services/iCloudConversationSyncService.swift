import Foundation

nonisolated struct ConversationMergeResult: Equatable, Sendable {
    let merged: [LocalConversation]
    let updatedFromRemote: [LocalConversation]
    let toUploadToRemote: [LocalConversation]
}

nonisolated enum ConversationSyncMerger {
    /// Non-destructive two-way merge by conversation UUID.
    /// Keeps the newer `updatedAt` version on conflict and preserves conversations present on only one side.
    static func merge(
        local: [LocalConversation],
        remote: [LocalConversation]
    ) -> ConversationMergeResult {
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

        for id in allIDs {
            switch (localByID[id], remoteByID[id]) {
            case (.some(let localItem), .some(let remoteItem)):
                if remoteItem.updatedAt > localItem.updatedAt {
                    merged.append(remoteItem)
                    updatedFromRemote.append(remoteItem)
                } else if localItem.updatedAt > remoteItem.updatedAt {
                    merged.append(localItem)
                    toUploadToRemote.append(localItem)
                } else {
                    merged.append(localItem)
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

        merged.sort { $0.updatedAt > $1.updatedAt }
        return ConversationMergeResult(
            merged: merged,
            updatedFromRemote: updatedFromRemote,
            toUploadToRemote: toUploadToRemote
        )
    }
}

nonisolated enum iCloudSyncAvailability: Equatable, Sendable {
    case available
    case unavailable
}

nonisolated struct iCloudSyncSummary: Equatable, Sendable {
    let importedCount: Int
    let uploadedCount: Int
    let syncedAt: Date
}

enum iCloudSyncError: LocalizedError, Sendable {
    case containerUnavailable

    var errorDescription: String? {
        switch self {
        case .containerUnavailable:
            String(localized: "iCloud Drive container is not available on this build or Apple Account. Sign in to iCloud and ensure the iCloud capability is enabled in Xcode.")
        }
    }
}

actor iCloudConversationSyncService {
    private static let folderName = "LocalMLXConversations"
    private let injectedRemoteDirectory: URL?
    private let fileManager = FileManager.default

    init(remoteDirectory: URL? = nil) {
        self.injectedRemoteDirectory = remoteDirectory?.standardizedFileURL
    }

    func availability() -> iCloudSyncAvailability {
        resolvedRemoteDirectory() != nil ? .available : .unavailable
    }

    func sync(with localStore: LocalConversationStore) async throws -> iCloudSyncSummary {
        guard let remoteDir = resolvedRemoteDirectory() else {
            throw iCloudSyncError.containerUnavailable
        }
        try fileManager.createDirectory(at: remoteDir, withIntermediateDirectories: true)

        let deletedIDs = readDeletedIDs(in: remoteDir)
        let localConversations = try await localStore.load().conversations
        let remoteConversations = try readRemoteConversations(in: remoteDir)
            .filter { !deletedIDs.contains($0.id) }
        let mergeResult = ConversationSyncMerger.merge(
            local: localConversations,
            remote: remoteConversations
        )

        for conversation in mergeResult.updatedFromRemote {
            _ = try await localStore.save(conversation)
        }
        for conversation in mergeResult.toUploadToRemote {
            try writeRemoteConversation(conversation, into: remoteDir)
        }

        return iCloudSyncSummary(
            importedCount: mergeResult.updatedFromRemote.count,
            uploadedCount: mergeResult.toUploadToRemote.count,
            syncedAt: .now
        )
    }

    func pushConversation(_ conversation: LocalConversation) throws {
        guard let remoteDir = resolvedRemoteDirectory() else { return }
        try fileManager.createDirectory(at: remoteDir, withIntermediateDirectories: true)
        try writeRemoteConversation(conversation, into: remoteDir)
    }

    func deleteRemoteConversation(id: UUID) throws {
        guard let remoteDir = resolvedRemoteDirectory() else { return }
        try fileManager.createDirectory(at: remoteDir, withIntermediateDirectories: true)

        var deletedIDs = readDeletedIDs(in: remoteDir)
        if deletedIDs.insert(id).inserted {
            let tombstonesURL = remoteDir.appendingPathComponent("deleted-ids.json")
            if let data = try? JSONEncoder().encode(Array(deletedIDs)) {
                try? coordinatedWrite(data, to: tombstonesURL)
            }
        }

        let targetURL = remoteDir.appendingPathComponent("\(id.uuidString).json")
        if fileManager.fileExists(atPath: targetURL.path) {
            try? fileManager.removeItem(at: targetURL)
        }
    }

    private func readDeletedIDs(in directory: URL) -> Set<UUID> {
        let tombstonesURL = directory.appendingPathComponent("deleted-ids.json")
        guard let data = coordinatedRead(at: tombstonesURL),
              let ids = try? JSONDecoder().decode([UUID].self, from: data)
        else { return [] }
        return Set(ids)
    }

    private func resolvedRemoteDirectory() -> URL? {
        if let injectedRemoteDirectory {
            return injectedRemoteDirectory
        }
        guard let containerURL = fileManager.url(forUbiquityContainerIdentifier: nil) else {
            return nil
        }
        return containerURL
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent(Self.folderName, isDirectory: true)
    }

    private func readRemoteConversations(in directory: URL) throws -> [LocalConversation] {
        guard fileManager.fileExists(atPath: directory.path) else { return [] }
        let files = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .ubiquitousItemDownloadingStatusKey],
            options: []
        )
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        var results: [LocalConversation] = []
        for fileURL in files {
            let ext = fileURL.pathExtension.lowercased()
            if ext == "icloud" {
                try? fileManager.startDownloadingUbiquitousItem(at: fileURL)
                continue
            }
            guard ext == "json", fileURL.lastPathComponent != "deleted-ids.json" else { continue }
            if let data = coordinatedRead(at: fileURL),
               let decoded = try? decoder.decode(LocalConversation.self, from: data) {
                results.append(decoded)
            }
        }
        return results
    }

    private func writeRemoteConversation(_ conversation: LocalConversation, into directory: URL) throws {
        let targetURL = directory.appendingPathComponent("\(conversation.id.uuidString).json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(conversation)
        try coordinatedWrite(data, to: targetURL)
    }

    private func coordinatedRead(at url: URL) -> Data? {
        var readData: Data?
        var coordError: NSError?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordError) { coordinatedURL in
            readData = try? Data(contentsOf: coordinatedURL)
        }
        return readData
    }

    private func coordinatedWrite(_ data: Data, to url: URL) throws {
        var coordError: NSError?
        var writeError: Error?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(writingItemAt: url, options: .forReplacing, error: &coordError) { coordinatedURL in
            do {
                try data.write(to: coordinatedURL, options: .atomic)
            } catch {
                writeError = error
            }
        }
        if let coordError { throw coordError }
        if let writeError { throw writeError }
    }
}
