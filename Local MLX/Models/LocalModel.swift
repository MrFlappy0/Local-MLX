import Foundation

nonisolated enum LocalModelKind: String, Codable, Hashable, Sendable {
    case text
    case vision

    var titleKey: String {
        switch self {
        case .text: "Text Model"
        case .vision: "Vision Model"
        }
    }

    var title: String {
        switch self {
        case .text: String(localized: "Text Model")
        case .vision: String(localized: "Vision Model")
        }
    }
}

nonisolated struct LocalModel: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let name: String
    let directoryName: String
    let importedAt: Date
    let kind: LocalModelKind

    init(
        id: UUID,
        name: String,
        directoryName: String,
        importedAt: Date,
        kind: LocalModelKind = .text
    ) {
        self.id = id
        self.name = name
        self.directoryName = directoryName
        self.importedAt = importedAt
        self.kind = kind
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case directoryName
        case importedAt
        case kind
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(UUID.self, forKey: .id),
            name: try container.decode(String.self, forKey: .name),
            directoryName: try container.decode(String.self, forKey: .directoryName),
            importedAt: try container.decode(Date.self, forKey: .importedAt),
            kind: try container.decodeIfPresent(LocalModelKind.self, forKey: .kind) ?? .text
        )
    }
}
