import SwiftUI

/// One entry of the settings shell: either a settings page or a full workspace listed beside them.
enum SettingsDestination: Hashable, Identifiable {
    case category(SettingsCategory)
    case section(AppSection)

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .category(let category): category.title
        case .section(.discover): "Discover"
        case .section(.models): "Models"
        case .section(.documents): "Documents"
        case .section: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .category(let category): category.symbol
        case .section(.discover): "safari"
        case .section(.models): "square.stack.3d.up"
        case .section(.documents): "doc.text.magnifyingglass"
        case .section: "gearshape"
        }
    }

    /// The entry matching what the app currently shows, or nil outside the settings shell.
    static func current(section: AppSection?, category: SettingsCategory) -> SettingsDestination? {
        switch section {
        case .settings: .category(category)
        case .settingsGeneration: .category(.chatAndGeneration)
        case .settingsLocalAPI: .category(.localAPI)
        case .skills: .category(.skills)
        case .discover: .section(.discover)
        case .models: .section(.models)
        case .documents: .section(.documents)
        case .chat, .compare, .history, nil: nil
        }
    }
}

/// A titled group of the settings list. Every page has its own row: there is no second level.
struct SettingsGroup: Identifiable {
    let id: String
    let title: LocalizedStringKey
    let destinations: [SettingsDestination]

    /// The settings pages of the group, without the workspaces listed beside them.
    var categories: [SettingsCategory] {
        destinations.compactMap { destination in
            if case .category(let category) = destination { category } else { nil }
        }
    }

    static let all: [SettingsGroup] = [
        SettingsGroup(id: "app", title: "App", destinations: [
            .category(.general), .category(.appearance), .category(.iCloud), .category(.privacy)
        ]),
        SettingsGroup(id: "models", title: "Models", destinations: [
            .section(.models), .section(.discover), .category(.storage),
            .category(.modelDefaults), .category(.performance)
        ]),
        SettingsGroup(id: "assistant", title: "Assistant", destinations: [
            .category(.chatAndGeneration), .category(.memory), .category(.skills),
            .category(.voice), .section(.documents)
        ]),
        SettingsGroup(id: "integrations", title: "Integrations", destinations: [
            .category(.mcp), .category(.webSearch), .category(.localAPI)
        ])
    ]
}
