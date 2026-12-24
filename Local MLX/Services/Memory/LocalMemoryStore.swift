import Foundation

/// One durable fact about the user, kept on the device and, if allowed, in their iCloud Drive.
nonisolated struct MemoryEntry: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    var text: String
    var updatedAt: Date

    init(id: UUID = UUID(), text: String, updatedAt: Date = .now) {
        self.id = id
        self.text = text
        self.updatedAt = updatedAt
    }
}

nonisolated struct MemoryDocument: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion = Self.currentSchemaVersion
    var entries: [MemoryEntry] = []
    /// Deletion dates by entry ID, so a removed memory doesn't come back from another device.
    var deleted: [String: Date] = [:]

    /// Newest edit wins, and a deletion wins over any older edit.
    func merged(with other: MemoryDocument) -> MemoryDocument {
        let tombstones = deleted.merging(other.deleted) { max($0, $1) }
        let byID = Dictionary((entries + other.entries).map { ($0.id, $0) }) { a, b in
            a.updatedAt >= b.updatedAt ? a : b
        }
        let kept = byID.values
            .filter { entry in tombstones[entry.id.uuidString].map { $0 < entry.updatedAt } ?? true }
            .sorted { ($0.updatedAt, $0.id.uuidString) > ($1.updatedAt, $1.id.uuidString) }
        return MemoryDocument(entries: kept, deleted: tombstones)
    }
}

nonisolated enum MemoryPreferenceKeys {
    static let enabled = "localMLX.memoryEnabled"
    static let autoCapture = "localMLX.memoryAutoCapture"

    /// Both default to on until the user turns them off.
    static func isOn(_ key: String, in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: key) as? Bool ?? true
    }
}

actor LocalMemoryStore {
    static let shared = LocalMemoryStore()
    static let entryLimit = 100
    static let textLimit = 300

    private let injectedFileURL: URL?
    private let fileManager = FileManager.default

    init(fileURL: URL? = nil) {
        injectedFileURL = fileURL?.standardizedFileURL
    }

    func document() throws -> MemoryDocument {
        let url = try fileURL()
        guard fileManager.fileExists(atPath: url.path) else { return MemoryDocument() }
        return try JSONDecoder().decode(MemoryDocument.self, from: Data(contentsOf: url))
    }

    func entries() throws -> [MemoryEntry] {
        try document().entries
    }

    /// Returns false when the text is empty, already known or looks like a secret.
    @discardableResult
    func add(_ text: String) throws -> Bool {
        try remember(text) != nil
    }

    /// Like `add`, returning the new entry so it can be undone.
    func remember(_ text: String) throws -> MemoryEntry? {
        let cleaned = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.textLimit))
        guard !cleaned.isEmpty, !MemoryExtractor.looksSensitive(cleaned) else { return nil }
        var document = try document()
        guard !document.entries.contains(where: { $0.text.localizedCaseInsensitiveCompare(cleaned) == .orderedSame })
        else { return nil }
        let entry = MemoryEntry(text: cleaned)
        document.entries.insert(entry, at: 0)
        for dropped in document.entries.dropFirst(Self.entryLimit) {
            document.deleted[dropped.id.uuidString] = .now
        }
        document.entries = Array(document.entries.prefix(Self.entryLimit))
        try save(document)
        return entry
    }

    func delete(id: UUID) throws {
        var document = try document()
        document.entries.removeAll { $0.id == id }
        document.deleted[id.uuidString] = .now
        try save(document)
    }

    func deleteAll() throws {
        var document = try document()
        for entry in document.entries {
            document.deleted[entry.id.uuidString] = .now
        }
        document.entries = []
        try save(document)
    }

    /// Merges the iCloud copy and returns what both sides should now hold.
    func merge(_ remote: MemoryDocument) throws -> MemoryDocument {
        let local = try document()
        let merged = local.merged(with: remote)
        if merged != local { try save(merged) }
        return merged
    }

    private func save(_ document: MemoryDocument) throws {
        let url = try fileURL()
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(document).write(to: url, options: .atomic)
    }

    private func fileURL() throws -> URL {
        if let injectedFileURL { return injectedFileURL }
        let base = try fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return base.appendingPathComponent("Local MLX", isDirectory: true).appendingPathComponent("memory.json")
    }
}
