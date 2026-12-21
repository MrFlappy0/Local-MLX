import Foundation

/// Keeps one optional system instruction per project name.
///
/// Additive by design: conversations still carry only their `projectName` label and their own
/// `systemInstruction`. This store lives beside them (UserDefaults), so no conversation file is migrated.
nonisolated struct ProjectInstructionStore: Sendable {
    static let maxLength = 8_000
    private static let defaultsKey = "projectInstructions.v1"

    nonisolated(unsafe) private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func instruction(for project: String) -> String? {
        let value = all()[Self.normalize(project)]
        return value?.isEmpty == false ? value : nil
    }

    func setInstruction(_ instruction: String, for project: String) {
        let name = Self.normalize(project)
        guard !name.isEmpty else { return }
        var map = all()
        let trimmed = String(instruction.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxLength))
        if trimmed.isEmpty {
            map.removeValue(forKey: name)
        } else {
            map[name] = trimmed
        }
        if let data = try? JSONEncoder().encode(map) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }

    private func all() -> [String: String] {
        guard let data = defaults.data(forKey: Self.defaultsKey),
              let map = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return map
    }

    private static func normalize(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
