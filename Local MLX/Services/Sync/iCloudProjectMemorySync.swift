import Foundation

/// What iCloud holds about projects: every memory choice, and the facts of the projects that keep
/// their own. Facts never pass through the shared `memory.json`.
nonisolated struct iCloudProjectChoicesDocument: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion = Self.currentSchemaVersion
    var projects: [String: ProjectMemoryChoice] = [:]
}

nonisolated struct iCloudProjectFactsDocument: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion = Self.currentSchemaVersion
    var projects: [String: MemoryDocument] = [:]
}

extension iCloudConversationSyncService {
    /// Choices travel whenever iCloud sync is on, so a fact is never shared by mistake.
    /// Facts travel only with memory sync, and after it: they obey its "forget everything".
    func syncProjectMemory(with store: LocalMemoryStore, includingFacts: Bool) async throws {
        try await syncProjectChoices(with: store)
        if includingFacts { try await syncProjectFacts(with: store) }
    }

    /// Records the choice a chat arrived with, and returns the chat without the mark.
    func adoptingMemoryChoice(_ conversation: LocalConversation) -> LocalConversation {
        var result = conversation
        result.ownMemorySince = nil
        if let since = conversation.ownMemorySince, let project = conversation.normalizedProjectName {
            projects.adopt(ProjectMemoryChoice(usesOwnMemory: true, changedAt: since), for: project)
        }
        return result
    }

    func markingMemoryChoice(_ conversation: LocalConversation) -> LocalConversation {
        var result = conversation
        result.ownMemorySince = ownMemorySince(conversation)
        return result
    }

    /// True when the file in iCloud doesn't yet say what this device knows about its project.
    func lacksMemoryMark(_ remote: LocalConversation) -> Bool {
        guard let since = ownMemorySince(remote) else { return false }
        return remote.ownMemorySince.map { since.timeIntervalSince($0) > 0.001 } ?? true
    }

    private func ownMemorySince(_ conversation: LocalConversation) -> Date? {
        guard let project = conversation.normalizedProjectName,
              let choice = projects.memoryChoices()[project], choice.usesOwnMemory else { return nil }
        return choice.changedAt
    }

    private func syncProjectChoices(with store: LocalMemoryStore) async throws {
        let url = try libraryFile("project-memory-choices.json")
        var remote = iCloudProjectChoicesDocument()
        if let data = try coordinatedReadData(at: url) {
            guard let document = try? Self.makeDecoder().decode(iCloudProjectChoicesDocument.self, from: data),
                  document.schemaVersion == iCloudProjectChoicesDocument.currentSchemaVersion else {
                throw iCloudSyncError.remoteMetadataUnreadable
            }
            remote = document
        }

        for (project, choice) in remote.projects {
            projects.adopt(choice, for: project)
        }
        let merged = iCloudProjectChoicesDocument(projects: projects.memoryChoices())
        // A project deleted on another device loses its facts here, whether or not facts sync.
        for (project, choice) in merged.projects {
            if let forgottenAt = choice.forgottenAt {
                try await store.store(forProject: project).forget(before: forgottenAt)
            }
        }
        try await write(merged, replacing: remote, to: url)
    }

    private func syncProjectFacts(with store: LocalMemoryStore) async throws {
        let url = try libraryFile("project-facts.json")
        var remote = iCloudProjectFactsDocument()
        if let data = try coordinatedReadData(at: url) {
            guard let document = try? Self.makeDecoder().decode(iCloudProjectFactsDocument.self, from: data),
                  document.schemaVersion == iCloudProjectFactsDocument.currentSchemaVersion else {
                throw iCloudSyncError.remoteMetadataUnreadable
            }
            remote = document
        }

        let choices = projects.memoryChoices()
        let forgotEverythingAt = try await store.document().forgottenAt
        var result = iCloudProjectFactsDocument()
        for project in Set(remote.projects.keys).union(choices.keys) {
            var incoming = remote.projects[project] ?? MemoryDocument()
            incoming.forgottenAt = [incoming.forgottenAt, forgotEverythingAt, choices[project]?.forgottenAt]
                .compactMap(\.self).max()
            // Only a project's own store ever receives these facts. A project back to shared
            // trades deletions only.
            let own = choices[project]?.usesOwnMemory == true
            let update = own ? incoming : MemoryDocument(deleted: incoming.deleted, forgottenAt: incoming.forgottenAt)
            let kept = try await store.store(forProject: project).merge(update)
            let facts = own ? kept : incoming.merged(with: MemoryDocument(deleted: kept.deleted))
            if !facts.entries.isEmpty || !facts.deleted.isEmpty {
                result.projects[project] = facts
            }
        }
        try await write(result, replacing: remote, to: url)
    }

    private func libraryFile(_ name: String) throws -> URL {
        let libraryDir = try requireRemoteDirectory().appendingPathComponent("Library", isDirectory: true)
        try FileManager.default.createDirectory(at: libraryDir, withIntermediateDirectories: true)
        return libraryDir.appendingPathComponent(name)
    }

    /// Compares what would be written: the file keeps less date precision than memory does.
    /// A document never written before and still empty creates no file.
    private func write<Document: Encodable>(_ document: Document, replacing remote: Document, to url: URL) async throws {
        let encoder = Self.makeEncoder()
        let data = try encoder.encode(document)
        if try encoder.encode(remote) != data {
            try await coordinatedWriteWithRetry(data, to: url)
        }
    }
}
