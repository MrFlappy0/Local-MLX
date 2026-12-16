import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

nonisolated struct LocalMLXWidgetConversationSummary: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let title: String
    let updatedAt: Date
    let modelName: String?
}

nonisolated struct LocalMLXWidgetSnapshot: Codable, Equatable, Sendable {
    static let storageKey = "localMLX.widgetSnapshot.v1"
    static let appGroupIdentifier = "group.com.theonoel.LocalMLX"

    let activeModelName: String?
    let modelStatus: String
    let isGenerating: Bool
    let lastTokensPerSecond: Double?
    let loadedModelMemoryBytes: Int?
    let recentConversations: [LocalMLXWidgetConversationSummary]
    let updatedAt: Date
}

nonisolated enum LocalMLXWidgetSnapshotStore {
    static func sharedDefaults() -> UserDefaults {
        guard FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: LocalMLXWidgetSnapshot.appGroupIdentifier
        ) != nil else {
            return .standard
        }
        return UserDefaults(suiteName: LocalMLXWidgetSnapshot.appGroupIdentifier) ?? .standard
    }

    static func load() -> LocalMLXWidgetSnapshot? {
        let defaults = sharedDefaults()
        guard let data = defaults.data(forKey: LocalMLXWidgetSnapshot.storageKey) else {
            return nil
        }
        return try? JSONDecoder().decode(LocalMLXWidgetSnapshot.self, from: data)
    }

    static func save(_ snapshot: LocalMLXWidgetSnapshot) {
        if let existing = load(),
           existing.activeModelName == snapshot.activeModelName,
           existing.modelStatus == snapshot.modelStatus,
           existing.isGenerating == snapshot.isGenerating,
           existing.lastTokensPerSecond == snapshot.lastTokensPerSecond,
           existing.loadedModelMemoryBytes == snapshot.loadedModelMemoryBytes,
           existing.recentConversations == snapshot.recentConversations {
            return
        }
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        sharedDefaults().set(data, forKey: LocalMLXWidgetSnapshot.storageKey)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
