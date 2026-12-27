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

/// One of the few entries of the settings list. Its pages are switched from a bar above them.
struct SettingsHub: Identifiable {
    let id: String
    let title: LocalizedStringKey
    /// The first destination is the one the entry opens, and gives it its icon.
    let destinations: [SettingsDestination]

    /// The settings pages of the hub, without the workspaces listed beside them.
    var categories: [SettingsCategory] {
        destinations.compactMap { destination in
            if case .category(let category) = destination { category } else { nil }
        }
    }

    static let all: [SettingsHub] = [
        SettingsHub(id: "models", title: "Models", destinations: [
            .section(.models), .section(.discover), .category(.storage),
            .category(.modelDefaults), .category(.performance)
        ]),
        SettingsHub(id: "documents", title: "Documents", destinations: [.section(.documents)]),
        SettingsHub(id: "general", title: "General", destinations: [
            .category(.general), .category(.appearance)
        ]),
        SettingsHub(id: "assistant", title: "Assistant", destinations: [
            .category(.chatAndGeneration), .category(.memory), .category(.skills)
        ]),
        SettingsHub(id: "voice", title: "Voice", destinations: [.category(.voice)]),
        SettingsHub(id: "integrations", title: "Integrations", destinations: [
            .category(.mcp), .category(.webSearch), .category(.localAPI)
        ]),
        SettingsHub(id: "icloud", title: "iCloud Sync", destinations: [.category(.iCloud)]),
        SettingsHub(id: "privacy", title: "Privacy & About", destinations: [.category(.privacy)])
    ]

    static func containing(_ destination: SettingsDestination) -> SettingsHub? {
        all.first { $0.destinations.contains(destination) }
    }
}
