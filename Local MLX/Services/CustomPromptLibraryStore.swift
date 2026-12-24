import Foundation

nonisolated struct CustomSystemPrompt: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    var title: String
    var content: String
    var category: String
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String,
        content: String,
        category: String = "",
        updatedAt: Date = .now
    ) {
        self.id = id
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.content = content.trimmingCharacters(in: .whitespacesAndNewlines)
        self.category = category.trimmingCharacters(in: .whitespacesAndNewlines)
        self.updatedAt = updatedAt
    }
}

actor CustomPromptLibraryStore {
    static let shared = CustomPromptLibraryStore()

    private struct StorageDocument: Codable {
        let schemaVersion: Int
        let prompts: [CustomSystemPrompt]
        /// Deletion dates by prompt ID; absent in files written before tombstones.
        var deleted: [String: Date]?
    }

    private static let schemaVersion = 1
    private static let fileName = "prompt-library.json"

    private let injectedFileURL: URL?
    private let fileManager = FileManager.default

    init(fileURL: URL? = nil) {
        self.injectedFileURL = fileURL?.standardizedFileURL
    }

    func prompts() throws -> [CustomSystemPrompt] {
        (try document()?.prompts ?? []).sorted { $0.updatedAt > $1.updatedAt }
    }

    private func document() throws -> StorageDocument? {
        let url = try resolveFileURL()
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(StorageDocument.self, from: data)
    }

    @discardableResult
    func add(title: String, content: String, category: String = "") throws -> [CustomSystemPrompt] {
        let prompt = CustomSystemPrompt(title: title, content: content, category: category)
        guard !prompt.title.isEmpty, !prompt.content.isEmpty else {
            throw CustomPromptLibraryError.invalidPrompt
        }
        var existing = (try? prompts()) ?? []
        existing.insert(prompt, at: 0)
        try save(existing)
        return existing
    }

    @discardableResult
    func update(_ updated: CustomSystemPrompt) throws -> [CustomSystemPrompt] {
        let cleaned = CustomSystemPrompt(
            id: updated.id,
            title: updated.title,
            content: updated.content,
            category: updated.category,
            updatedAt: .now
        )
        guard !cleaned.title.isEmpty, !cleaned.content.isEmpty else {
            throw CustomPromptLibraryError.invalidPrompt
        }
        var existing = (try? prompts()) ?? []
        if let index = existing.firstIndex(where: { $0.id == cleaned.id }) {
            existing[index] = cleaned
        } else {
            existing.insert(cleaned, at: 0)
        }
        try save(existing)
        return existing
    }

    @discardableResult
    func delete(id: UUID) throws -> [CustomSystemPrompt] {
        var existing = (try? prompts()) ?? []
        existing.removeAll { $0.id == id }
        var deleted = (try? document()?.deleted) ?? [:]
        deleted[id.uuidString] = .now
        try save(existing, deleted: deleted)
        return existing
    }

    /// Merges remote custom system prompts with local prompts non-destructively by `id` (`updatedAt` wins).
    func mergeRemotePrompts(
        _ remote: [CustomSystemPrompt],
        remoteDeleted: [String: Date] = [:]
    ) throws -> (merged: [CustomSystemPrompt], toUpload: [CustomSystemPrompt], deleted: [String: Date]) {
        let localDeleted = (try? document()?.deleted) ?? [:]
        let deleted = localDeleted.merging(remoteDeleted) { max($0, $1) }
        let local = (try? prompts()) ?? []
        let localByID = Dictionary(local.map { ($0.id, $0) }, uniquingKeysWith: { a, b in a.updatedAt >= b.updatedAt ? a : b })
        let remoteByID = Dictionary(remote.map { ($0.id, $0) }, uniquingKeysWith: { a, b in a.updatedAt >= b.updatedAt ? a : b })

        let allIDs = Set(localByID.keys).union(remoteByID.keys)
        var merged: [CustomSystemPrompt] = []
        var toUpload: [CustomSystemPrompt] = []
        var localChanged = false

        for id in allIDs {
            switch (localByID[id], remoteByID[id]) {
            case (.some(let l), .some(let r)):
                if r.updatedAt > l.updatedAt {
                    merged.append(r)
                    localChanged = true
                } else if l.updatedAt > r.updatedAt {
                    merged.append(l)
                    toUpload.append(l)
                } else {
                    merged.append(l)
                }
            case (.some(let l), .none):
                merged.append(l)
                toUpload.append(l)
            case (.none, .some(let r)):
                merged.append(r)
                localChanged = true
            case (.none, .none):
                break
            }
        }

        // A prompt edited after its deletion elsewhere survives.
        func isDeleted(_ prompt: CustomSystemPrompt) -> Bool {
            deleted[prompt.id.uuidString].map { $0 >= prompt.updatedAt } ?? false
        }
        if merged.contains(where: isDeleted) { localChanged = true }
        merged.removeAll(where: isDeleted)
        toUpload.removeAll(where: isDeleted)
        merged.sort { $0.updatedAt > $1.updatedAt }
        if localChanged || deleted != localDeleted {
            try save(merged, deleted: deleted)
        }
        return (merged, toUpload, deleted)
    }

    private func save(_ prompts: [CustomSystemPrompt], deleted: [String: Date]? = nil) throws {
        let url = try resolveFileURL()
        let directory = url.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: directory.path) {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        // Adding or editing keeps the recorded deletions.
        let payload = StorageDocument(
            schemaVersion: Self.schemaVersion,
            prompts: prompts,
            deleted: deleted ?? (try? document()?.deleted)
        )
        let data = try JSONEncoder().encode(payload)
        try data.write(to: url, options: .atomic)
    }

    private func resolveFileURL() throws -> URL {
        if let injectedFileURL {
            return injectedFileURL
        }
        guard let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            throw CustomPromptLibraryError.storageUnavailable
        }
        return base
            .appendingPathComponent("Local MLX", isDirectory: true)
            .appendingPathComponent(Self.fileName, isDirectory: false)
    }
}

private enum CustomPromptLibraryError: LocalizedError, Sendable {
    case invalidPrompt
    case storageUnavailable

    var errorDescription: String? {
        switch self {
        case .invalidPrompt:
            localizedString("Enter a title and content for the custom prompt.")
        case .storageUnavailable:
            localizedString("Local prompt storage is unavailable.")
        }
    }
}
