import Foundation

/// What a project gives its chats besides the instruction: default skills, a document workspace
/// and whether it keeps a memory of its own.
/// Skills and workspace are references by ID, so one that no longer exists is simply ignored.
nonisolated struct ProjectSetup: Codable, Equatable, Sendable {
    var skillIDs: [UUID] = []
    var workspaceID: UUID?
    /// The project's chats read and write their own facts instead of the shared memory.
    var usesOwnMemory = false

    var isEmpty: Bool { skillIDs.isEmpty && workspaceID == nil && !usesOwnMemory }
}

nonisolated extension ProjectSetup {
    /// A setup saved by an earlier version has no memory choice: it shares the memory.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        skillIDs = try values.decodeIfPresent([UUID].self, forKey: .skillIDs) ?? []
        workspaceID = try values.decodeIfPresent(UUID.self, forKey: .workspaceID)
        usesOwnMemory = try values.decodeIfPresent(Bool.self, forKey: .usesOwnMemory) ?? false
    }
}

/// A project's memory choice and when it was made: the part of its setup that iCloud carries.
nonisolated struct ProjectMemoryChoice: Codable, Equatable, Sendable {
    var usesOwnMemory: Bool
    var changedAt: Date
    /// Set when the project was deleted: facts saved before it are gone everywhere.
    var forgottenAt: Date?

    /// The later choice wins; made at the same time, a memory of its own wins.
    func merged(with other: ProjectMemoryChoice) -> ProjectMemoryChoice {
        var result = changedAt > other.changedAt || (changedAt == other.changedAt && usesOwnMemory) ? self : other
        result.forgottenAt = [forgottenAt, other.forgottenAt].compactMap(\.self).max()
        return result
    }
}

/// Keeps one optional setup per project name.
///
/// Stored in UserDefaults beside `ProjectInstructionStore`: it stays on this device, like the
/// document workspaces it points to, and no conversation file is migrated. Only the memory choice
/// also travels through iCloud.
nonisolated struct ProjectSetupStore: Sendable {
    private static let defaultsKey = "projectSetups.v1"
    private static let choicesKey = "projectMemoryChoices.v1"
    /// iCloud sync writes off the main actor, and both maps are read before being written.
    private static let lock = NSRecursiveLock()

    nonisolated(unsafe) private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func setup(for project: String) -> ProjectSetup {
        all()[Self.normalize(project)] ?? ProjectSetup()
    }

    func setSetup(_ setup: ProjectSetup, for project: String, at date: Date = .now) {
        let name = Self.normalize(project)
        guard !name.isEmpty else { return }
        Self.lock.withLock {
            if setup.usesOwnMemory != self.setup(for: name).usesOwnMemory {
                var choice = memoryChoices()[name] ?? ProjectMemoryChoice(usesOwnMemory: false, changedAt: date)
                choice.usesOwnMemory = setup.usesOwnMemory
                choice.changedAt = date
                record(choice, for: name)
            }
            write(setup, for: name)
        }
    }

    /// Removes the setup of a deleted project and remembers when, for the other devices.
    func forget(_ project: String, at date: Date = .now) {
        let name = Self.normalize(project)
        guard !name.isEmpty else { return }
        Self.lock.withLock {
            record(ProjectMemoryChoice(usesOwnMemory: false, changedAt: date, forgottenAt: date), for: name)
            write(ProjectSetup(), for: name)
        }
    }

    /// Every choice known here, by project name.
    func memoryChoices() -> [String: ProjectMemoryChoice] {
        var choices = recordedChoices()
        // A choice made before dates were kept is the oldest there can be.
        for (name, setup) in all() where setup.usesOwnMemory && choices[name] == nil {
            choices[name] = ProjectMemoryChoice(usesOwnMemory: true, changedAt: Date(timeIntervalSince1970: 0))
        }
        return choices
    }

    /// Applies a choice received from iCloud, unless a later one was made here.
    func adopt(_ choice: ProjectMemoryChoice, for project: String) {
        let name = Self.normalize(project)
        guard !name.isEmpty else { return }
        Self.lock.withLock {
            let merged = memoryChoices()[name].map { $0.merged(with: choice) } ?? choice
            record(merged, for: name)
            var setup = setup(for: name)
            setup.usesOwnMemory = merged.usesOwnMemory
            write(setup, for: name)
        }
    }

    private func write(_ setup: ProjectSetup, for name: String) {
        var map = all()
        map[name] = setup.isEmpty ? nil : setup
        if let data = try? JSONEncoder().encode(map) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }

    private func record(_ choice: ProjectMemoryChoice, for name: String) {
        var choices = recordedChoices()
        choices[name] = choice
        if let data = try? JSONEncoder().encode(choices) {
            defaults.set(data, forKey: Self.choicesKey)
        }
    }

    private func all() -> [String: ProjectSetup] {
        guard let data = defaults.data(forKey: Self.defaultsKey),
              let map = try? JSONDecoder().decode([String: ProjectSetup].self, from: data) else { return [:] }
        return map
    }

    private func recordedChoices() -> [String: ProjectMemoryChoice] {
        guard let data = defaults.data(forKey: Self.choicesKey),
              let map = try? JSONDecoder().decode([String: ProjectMemoryChoice].self, from: data) else { return [:] }
        return map
    }

    private static func normalize(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
