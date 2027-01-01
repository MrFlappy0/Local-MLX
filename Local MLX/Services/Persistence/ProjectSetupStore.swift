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

/// Keeps one optional setup per project name.
///
/// Stored in UserDefaults beside `ProjectInstructionStore`: it stays on this device, like the
/// document workspaces it points to, and no conversation file is migrated.
nonisolated struct ProjectSetupStore: Sendable {
    private static let defaultsKey = "projectSetups.v1"

    nonisolated(unsafe) private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func setup(for project: String) -> ProjectSetup {
        all()[Self.normalize(project)] ?? ProjectSetup()
    }

    func setSetup(_ setup: ProjectSetup, for project: String) {
        let name = Self.normalize(project)
        guard !name.isEmpty else { return }
        var map = all()
        map[name] = setup.isEmpty ? nil : setup
        if let data = try? JSONEncoder().encode(map) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }

    private func all() -> [String: ProjectSetup] {
        guard let data = defaults.data(forKey: Self.defaultsKey),
              let map = try? JSONDecoder().decode([String: ProjectSetup].self, from: data) else { return [:] }
        return map
    }

    private static func normalize(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
