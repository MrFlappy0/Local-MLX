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
    }

    private static let schemaVersion = 1
    private static let fileName = "prompt-library.json"

    private let injectedFileURL: URL?
    private let fileManager = FileManager.default

    init(fileURL: URL? = nil) {
        self.injectedFileURL = fileURL?.standardizedFileURL
    }

    func prompts() throws -> [CustomSystemPrompt] {
        let url = try resolveFileURL()
        guard fileManager.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        let decoded = try JSONDecoder().decode(StorageDocument.self, from: data)
        return decoded.prompts.sorted { $0.updatedAt > $1.updatedAt }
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
        try save(existing)
        return existing
    }

    /// Merges remote custom system prompts with local prompts non-destructively by `id` (`updatedAt` wins).
    func mergeRemotePrompts(_ remote: [CustomSystemPrompt]) throws -> (merged: [CustomSystemPrompt], toUpload: [CustomSystemPrompt]) {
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

        merged.sort { $0.updatedAt > $1.updatedAt }
        if localChanged {
            try save(merged)
        }
        return (merged, toUpload)
    }

    private func save(_ prompts: [CustomSystemPrompt]) throws {
        let url = try resolveFileURL()
        let directory = url.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: directory.path) {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let payload = StorageDocument(schemaVersion: Self.schemaVersion, prompts: prompts)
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
            String(localized: "Enter a title and content for the custom prompt.")
        case .storageUnavailable:
            String(localized: "Local prompt storage is unavailable.")
        }
    }
}
