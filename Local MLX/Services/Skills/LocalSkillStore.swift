import Foundation

private nonisolated struct PersistedSkillsSnapshot: Codable, Sendable {
    let schemaVersion: Int
    let skills: [LocalSkill]
    /// Deletion dates by skill ID, so a deleted skill does not come back from iCloud.
    var deleted: [String: Date]?
}

actor LocalSkillStore {
    static let shared = LocalSkillStore()
    private static let currentSchemaVersion = 1

    private let fileManager = FileManager.default
    private let injectedRootURL: URL?

    init(rootURL: URL? = nil) {
        self.injectedRootURL = rootURL
    }

    func load() throws -> [LocalSkill] {
        let fileURL = try skillsFileURL()
        guard fileManager.fileExists(atPath: fileURL.path) else {
            let seeded = LocalSkillBuiltIns.all
            try persist(seeded)
            return seeded
        }

        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            let snapshot = try decoder.decode(PersistedSkillsSnapshot.self, from: data)
            guard snapshot.schemaVersion == Self.currentSchemaVersion else {
                throw LocalSkillError.unsupportedArchive
            }
            return mergeBuiltIns(with: snapshot.skills)
        } catch {
            let quarantineURL = fileURL.deletingLastPathComponent()
                .appendingPathComponent("skills.corrupted-\(UUID().uuidString).json")
            try fileManager.moveItem(at: fileURL, to: quarantineURL)
            let seeded = LocalSkillBuiltIns.all
            try persist(seeded)
            return seeded
        }
    }

    func saveSkill(_ skill: LocalSkill) throws -> [LocalSkill] {
        var skills = try load()
        var updated = skill
        updated.updatedAt = .now
        if let index = skills.firstIndex(where: { $0.id == updated.id }) {
            skills[index] = updated
        } else {
            skills.append(updated)
        }
        try persist(skills)
        return skills
    }

    func deleteSkill(id: UUID) throws -> [LocalSkill] {
        var skills = try load()
        guard let existing = skills.first(where: { $0.id == id }) else {
            throw LocalSkillError.skillNotFound
        }
        guard !existing.isBuiltIn else {
            throw LocalSkillError.duplicateBuiltInDeletion
        }
        skills.removeAll { $0.id == id }
        var deleted = deletions()
        deleted[id.uuidString] = .now
        try persist(skills, deleted: deleted)
        return skills
    }

    func duplicateSkill(id: UUID) throws -> (created: LocalSkill, all: [LocalSkill]) {
        var skills = try load()
        guard let original = skills.first(where: { $0.id == id }) else {
            throw LocalSkillError.skillNotFound
        }
        let copy = LocalSkill(
            name: "\(original.name) Copy",
            summary: original.summary,
            instructions: original.instructions,
            category: original.category,
            tags: original.tags,
            version: original.version,
            author: original.author,
            sourceDescription: "Duplicated from \(original.name)",
            references: original.references,
            requiredCapabilities: original.requiredCapabilities,
            unsupportedScripts: original.unsupportedScripts,
            isBuiltIn: false,
            isEnabled: original.isEnabled,
            isFavorite: false
        )
        skills.append(copy)
        try persist(skills)
        return (copy, skills)
    }

    func toggleEnabled(id: UUID) throws -> [LocalSkill] {
        var skills = try load()
        guard let idx = skills.firstIndex(where: { $0.id == id }) else {
            throw LocalSkillError.skillNotFound
        }
        skills[idx].isEnabled.toggle()
        skills[idx].updatedAt = .now
        try persist(skills)
        return skills
    }

    func toggleFavorite(id: UUID) throws -> [LocalSkill] {
        var skills = try load()
        guard let idx = skills.firstIndex(where: { $0.id == id }) else {
            throw LocalSkillError.skillNotFound
        }
        skills[idx].isFavorite.toggle()
        skills[idx].updatedAt = .now
        try persist(skills)
        return skills
    }

    func importPreview(from url: URL) throws -> LocalSkillImportPreview {
        let existing = try load()
        let inspection = try LocalSkillImporter.inspectLocalURL(url)
        let hasDuplicate = existing.contains {
            $0.name.caseInsensitiveCompare(inspection.skill.name) == .orderedSame
        }
        var warnings = inspection.warnings
        if hasDuplicate {
            warnings.append("A skill named \"\(inspection.skill.name)\" is already installed. Importing will create a separate copy or you can rename it.")
        }
        return LocalSkillImportPreview(
            proposedSkill: inspection.skill,
            includedFiles: inspection.includedFiles,
            warnings: warnings,
            hasDuplicateName: hasDuplicate
        )
    }

    func importPreview(fromGitHubURL url: URL) async throws -> LocalSkillImportPreview {
        let existing = try load()
        let inspection = try await LocalSkillImporter.inspectGitHubURL(url)
        let hasDuplicate = existing.contains {
            $0.name.caseInsensitiveCompare(inspection.skill.name) == .orderedSame
        }
        var warnings = inspection.warnings
        if hasDuplicate {
            warnings.append("A skill named \"\(inspection.skill.name)\" is already installed.")
        }
        return LocalSkillImportPreview(
            proposedSkill: inspection.skill,
            includedFiles: inspection.includedFiles,
            warnings: warnings,
            hasDuplicateName: hasDuplicate
        )
    }

    func commitImport(_ preview: LocalSkillImportPreview) throws -> (imported: LocalSkill, all: [LocalSkill]) {
        var skills = try load()
        var imported = preview.proposedSkill
        imported.isBuiltIn = false
        imported.updatedAt = .now
        skills.append(imported)
        try persist(skills)
        return (imported, skills)
    }

    nonisolated func exportMarkdown(for skill: LocalSkill) -> String {
        LocalSkillParser.exportMarkdown(for: skill)
    }

    private func mergeBuiltIns(with stored: [LocalSkill]) -> [LocalSkill] {
        let storedByID = Dictionary(stored.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var result: [LocalSkill] = []
        for builtIn in LocalSkillBuiltIns.all {
            if let persisted = storedByID[builtIn.id] {
                var merged = builtIn
                merged.isEnabled = persisted.isEnabled
                merged.isFavorite = persisted.isFavorite
                result.append(merged)
            } else {
                result.append(builtIn)
            }
        }
        let builtInIDs = Set(LocalSkillBuiltIns.all.map(\.id))
        // A built-in that left the catalog is dropped, not kept as a user skill.
        let userSkills = stored.filter { !$0.isBuiltIn && !builtInIDs.contains($0.id) }
        result.append(contentsOf: userSkills)
        return result
    }

    /// Merges the user's own skills with those from iCloud; built-in skills never travel.
    /// The most recently edited copy wins, and a deletion wins over older edits.
    func mergeRemoteSkills(
        _ remote: [LocalSkill],
        remoteDeleted: [String: Date]
    ) throws -> (skills: [LocalSkill], deleted: [String: Date], localChanged: Bool, needsUpload: Bool) {
        let all = try load()
        let localDeleted = deletions()
        let deleted = localDeleted.merging(remoteDeleted) { max($0, $1) }
        let builtInIDs = Set(LocalSkillBuiltIns.all.map(\.id))
        let local = all.filter { !$0.isBuiltIn }
        var byID = Dictionary(local.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var localChanged = false
        var needsUpload = Set(deleted.keys) != Set(remoteDeleted.keys)

        for var skill in remote where !builtInIDs.contains(skill.id) {
            skill.isBuiltIn = false
            guard let existing = byID[skill.id] else {
                byID[skill.id] = skill
                localChanged = true
                continue
            }
            // The local file keeps whole seconds only.
            let difference = skill.updatedAt.timeIntervalSince(existing.updatedAt)
            if difference > 1 {
                byID[skill.id] = skill
                localChanged = true
            } else if difference < -1 {
                needsUpload = true
            }
        }
        let remoteIDs = Set(remote.map(\.id))
        if byID.keys.contains(where: { !remoteIDs.contains($0) }) { needsUpload = true }

        for (id, skill) in byID where deleted[id.uuidString].map({ $0 >= skill.updatedAt }) == true {
            byID[id] = nil
            if local.contains(where: { $0.id == id }) { localChanged = true }
            if remoteIDs.contains(id) { needsUpload = true }
        }

        let merged = byID.values.sorted { ($0.createdAt, $0.name) < ($1.createdAt, $1.name) }
        if localChanged || deleted != localDeleted {
            try persist(all.filter(\.isBuiltIn) + merged, deleted: deleted)
        }
        return (merged, deleted, localChanged, needsUpload)
    }

    private func deletions() -> [String: Date] {
        guard let url = try? skillsFileURL(), let data = try? Data(contentsOf: url) else { return [:] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(PersistedSkillsSnapshot.self, from: data))?.deleted ?? [:]
    }

    private func persist(_ skills: [LocalSkill], deleted: [String: Date]? = nil) throws {
        let deleted = deleted ?? deletions()
        let fileURL = try skillsFileURL()
        try fileManager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(
            PersistedSkillsSnapshot(schemaVersion: Self.currentSchemaVersion, skills: skills, deleted: deleted)
        )
        try data.write(to: fileURL, options: [.atomic])
    }

    private func skillsFileURL() throws -> URL {
        if let injectedRootURL {
            return injectedRootURL.appendingPathComponent("skills.json")
        }
        let appSupport = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return appSupport
            .appendingPathComponent("Local MLX", isDirectory: true)
            .appendingPathComponent("Skills", isDirectory: true)
            .appendingPathComponent("skills.json")
    }
}
