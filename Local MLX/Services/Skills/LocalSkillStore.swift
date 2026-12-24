import Foundation

private nonisolated struct PersistedSkillsSnapshot: Codable, Sendable {
    let schemaVersion: Int
    let skills: [LocalSkill]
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
        try persist(skills)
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
        let userSkills = stored.filter { !builtInIDs.contains($0.id) }
        result.append(contentsOf: userSkills)
        return result
    }

    private func persist(_ skills: [LocalSkill]) throws {
        let fileURL = try skillsFileURL()
        try fileManager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(
            PersistedSkillsSnapshot(schemaVersion: Self.currentSchemaVersion, skills: skills)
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
