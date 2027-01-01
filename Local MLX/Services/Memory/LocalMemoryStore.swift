import CryptoKit
import Foundation

/// One durable fact about the user, kept on the device and, if allowed, in their iCloud Drive.
nonisolated struct MemoryEntry: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    var text: String
    var updatedAt: Date
    /// Stored as text so a category added by a newer version never makes the file unreadable.
    var categoryName: String?
    /// Pinned facts are given to the model with every message.
    var isPinned: Bool?

    init(
        id: UUID = UUID(),
        text: String,
        updatedAt: Date = .now,
        category: MemoryCategory? = nil,
        isPinned: Bool = false
    ) {
        self.id = id
        self.text = text
        self.updatedAt = updatedAt
        self.categoryName = category?.rawValue
        self.isPinned = isPinned ? true : nil
    }

    var category: MemoryCategory {
        categoryName.flatMap(MemoryCategory.init(rawValue:)) ?? MemoryCategory.suggested(for: text)
    }

    var pinned: Bool { isPinned == true }
}

nonisolated struct MemoryDocument: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion = Self.currentSchemaVersion
    var entries: [MemoryEntry] = []
    /// Deletion dates by entry ID, so a removed memory doesn't come back from another device.
    var deleted: [String: Date] = [:]
    /// When everything was last forgotten: facts saved before it are gone everywhere.
    var forgottenAt: Date?

    /// iCloud files keep milliseconds, so "forget everything" covers its whole millisecond.
    static func isForgotten(_ date: Date, at forgottenAt: Date) -> Bool {
        date.timeIntervalSince(forgottenAt) < 0.001
    }

    /// Newest edit wins, and a deletion wins over any older edit or a later "forget everything".
    func merged(with other: MemoryDocument) -> MemoryDocument {
        let tombstones = deleted.merging(other.deleted) { max($0, $1) }
        let byID = Dictionary((entries + other.entries).map { ($0.id, $0) }) { a, b in
            a.updatedAt >= b.updatedAt ? a : b
        }
        let forgotten = [forgottenAt, other.forgottenAt].compactMap(\.self).max()
        let kept = byID.values
            .filter { entry in tombstones[entry.id.uuidString].map { $0 < entry.updatedAt } ?? true }
            .filter { entry in forgotten.map { !Self.isForgotten(entry.updatedAt, at: $0) } ?? true }
            .sorted { ($0.updatedAt, $0.id.uuidString) > ($1.updatedAt, $1.id.uuidString) }
        return MemoryDocument(entries: kept, deleted: tombstones, forgottenAt: forgotten)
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
    /// One store per project, so two writers never share a file.
    private var projectStores: [String: LocalMemoryStore] = [:]
    private static let projectsFolderName = "project-memory"

    init(fileURL: URL? = nil) {
        injectedFileURL = fileURL?.standardizedFileURL
    }

    func document() throws -> MemoryDocument {
        let url = try fileURL()
        guard fileManager.fileExists(atPath: url.path) else { return MemoryDocument() }
        let data = try Data(contentsOf: url)
        do {
            return try JSONDecoder().decode(MemoryDocument.self, from: data)
        } catch {
            // Set the damaged file aside, untouched, so that new facts can still be saved.
            let aside = url.deletingPathExtension().appendingPathExtension("damaged-\(UUID().uuidString).json")
            try fileManager.moveItem(at: url, to: aside)
            StoreDiagnostics.recordFailure(error, during: "Reading memory")
            return MemoryDocument()
        }
    }

    /// The facts kept by one project only.
    func store(forProject name: String) throws -> LocalMemoryStore {
        try store(inFolder: projectFolder(name))
    }

    private func store(inFolder folder: URL) -> LocalMemoryStore {
        if let store = projectStores[folder.lastPathComponent] { return store }
        let store = LocalMemoryStore(fileURL: folder.appendingPathComponent("memory.json"))
        projectStores[folder.lastPathComponent] = store
        return store
    }

    func forgetProject(_ name: String) throws {
        let folder = try projectFolder(name)
        guard fileManager.fileExists(atPath: folder.path) else { return }
        try fileManager.removeItem(at: folder)
    }

    /// Hashed: a project name may hold characters a file name cannot.
    private func projectFolder(_ name: String) throws -> URL {
        let key = SHA256.hash(data: Data(name.trimmingCharacters(in: .whitespacesAndNewlines).utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return try fileURL().deletingLastPathComponent()
            .appendingPathComponent(Self.projectsFolderName, isDirectory: true)
            .appendingPathComponent(key, isDirectory: true)
    }

    func entries() throws -> [MemoryEntry] {
        try document().entries
    }

    /// Returns false when the text is empty, already known or looks like a secret.
    @discardableResult
    func add(_ text: String) throws -> Bool {
        try remember(text) != nil
    }

    private static func wordSequence(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }

    /// Like `add`, returning the new entry so it can be undone.
    func remember(_ text: String) throws -> MemoryEntry? {
        let cleaned = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.textLimit))
        guard !cleaned.isEmpty, !MemoryExtractor.looksSensitive(cleaned) else { return nil }
        var document = try document()
        let words = MemoryRanker.words(in: cleaned)
        guard !document.entries.contains(where: {
            $0.text.localizedCaseInsensitiveCompare(cleaned) == .orderedSame
                || (!words.isEmpty && MemoryRanker.words(in: $0.text) == words)
        }) else { return nil }

        // The same sentence carried further replaces it, without a new entry to undo. Words merely
        // shared are not enough: "my friend's dog is named Rex" says nothing new about my dog.
        let sentence = Self.wordSequence(cleaned)
        if let index = document.entries.firstIndex(where: { entry in
            let known = Self.wordSequence(entry.text)
            return known.count >= 3 && sentence.count > known.count && sentence.starts(with: known)
        }) {
            document.entries[index].text = cleaned
            document.entries[index].updatedAt = .now
            try save(document)
            return nil
        }

        let entry = MemoryEntry(text: cleaned, category: MemoryCategory.suggested(for: cleaned))
        document.entries.insert(entry, at: 0)
        // Over the limit, the oldest facts that are not pinned go first.
        while document.entries.count > Self.entryLimit,
              let oldest = document.entries.lastIndex(where: { !$0.pinned && $0.id != entry.id }) {
            document.deleted[document.entries.remove(at: oldest).id.uuidString] = .now
        }
        try save(document)
        return entry
    }

    /// Rewrites one fact. Returns false when the new text is empty or looks like a secret.
    @discardableResult
    func update(id: UUID, text: String? = nil, category: MemoryCategory? = nil, isPinned: Bool? = nil) throws -> Bool {
        var document = try document()
        guard let index = document.entries.firstIndex(where: { $0.id == id }) else { return false }
        if let text {
            let cleaned = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.textLimit))
            guard !cleaned.isEmpty, !MemoryExtractor.looksSensitive(cleaned) else { return false }
            document.entries[index].text = cleaned
        }
        if let category { document.entries[index].categoryName = category.rawValue }
        if let isPinned { document.entries[index].isPinned = isPinned ? true : nil }
        document.entries[index].updatedAt = .now
        try save(document)
        return true
    }

    func delete(id: UUID) throws {
        var document = try document()
        document.entries.removeAll { $0.id == id }
        document.deleted[id.uuidString] = .now
        try save(document)
    }

    /// Each fact known here is marked deleted, so that no device brings it back.
    ///
    /// - Parameter memorySynced: also forget, on the other devices, the facts never received here.
    func deleteAll(memorySynced: Bool = false) async throws {
        var document = try document()
        for entry in document.entries {
            document.deleted[entry.id.uuidString] = .now
        }
        document.entries = []
        if memorySynced { document.forgottenAt = .now }
        try save(document)
        // Set-aside damaged files still hold personal facts.
        let folder = try fileURL().deletingLastPathComponent()
        for file in try fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        where file.lastPathComponent.hasPrefix("memory.damaged-") {
            try fileManager.removeItem(at: file)
        }
        let projects = folder.appendingPathComponent(Self.projectsFolderName, isDirectory: true)
        guard fileManager.fileExists(atPath: projects.path) else { return }
        for project in try fileManager.contentsOfDirectory(at: projects, includingPropertiesForKeys: nil) {
            try await store(inFolder: project).deleteAll(memorySynced: memorySynced)
        }
    }

    /// Merges the iCloud copy and returns what both sides should now hold.
    func merge(_ remote: MemoryDocument) async throws -> MemoryDocument {
        let local = try document()
        let merged = local.merged(with: remote)
        if merged != local { try save(merged) }
        // "Forget Everything" on another device reaches the project facts kept here too.
        // The file loses precision, so the same date read back is not a later one.
        if let date = merged.forgottenAt,
           local.forgottenAt.map({ date.timeIntervalSince($0) > 0.001 }) ?? true {
            try await forgetProjectFacts(before: date)
        }
        return merged
    }

    /// Drops the facts saved up to `date`, and writes nothing when there are none.
    func forget(before date: Date) async throws {
        guard try document().entries.contains(where: { MemoryDocument.isForgotten($0.updatedAt, at: date) }) else { return }
        _ = try await merge(MemoryDocument(forgottenAt: date))
    }

    private func forgetProjectFacts(before date: Date) async throws {
        let projects = try fileURL().deletingLastPathComponent()
            .appendingPathComponent(Self.projectsFolderName, isDirectory: true)
        guard fileManager.fileExists(atPath: projects.path) else { return }
        for folder in try fileManager.contentsOfDirectory(at: projects, includingPropertiesForKeys: nil) {
            try await store(inFolder: folder).forget(before: date)
            for file in try fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            where file.lastPathComponent.hasPrefix("memory.damaged-") {
                try fileManager.removeItem(at: file)
            }
        }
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
