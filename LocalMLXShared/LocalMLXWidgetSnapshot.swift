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

nonisolated struct LocalMLXWidgetProject: Codable, Equatable, Identifiable, Sendable {
    let name: String
    let conversations: [LocalMLXWidgetConversationSummary]

    var id: String { name }
}

/// What the loaded model held in memory when the app last published.
nonisolated struct LocalMLXWidgetMemory: Codable, Equatable, Sendable {
    let weightsBytes: Int64
    let workingBytes: Int64
    let limitBytes: Int64?
    let isOverLimit: Bool

    var usedBytes: Int64 { weightsBytes + workingBytes }

    func scale(physicalBytes: Int64) -> MemoryScale {
        MemoryScale(
            weightsBytes: weightsBytes,
            workingBytes: workingBytes,
            limitBytes: limitBytes,
            physicalBytes: physicalBytes,
            isOverLimit: isOverLimit
        )
    }
}

nonisolated struct LocalMLXWidgetSnapshot: Codable, Equatable, Sendable {
    static let storageKey = "localMLX.widgetSnapshot.v1"
    static let appGroupIdentifier = "group.com.theonoel.LocalMLX"
    /// The most chats a widget can list.
    static let chatLimit = 6
    static let projectLimit = 20
    /// Past this age a widget says when its measures were taken.
    static let staleInterval: TimeInterval = 15 * 60
    /// An unchanged snapshot is written again after this, so its date stays honest.
    static let refreshInterval: TimeInterval = 5 * 60

    let activeModelName: String?
    let modelStatus: String
    let isGenerating: Bool
    let lastTokensPerSecond: Double?
    let loadedModelMemoryBytes: Int?
    let recentConversations: [LocalMLXWidgetConversationSummary]
    let pinnedConversations: [LocalMLXWidgetConversationSummary]
    let projects: [LocalMLXWidgetProject]
    /// The app lock is on: widgets show their buttons and nothing about the chats.
    let isLocked: Bool
    /// Nil when nothing was measured: no model memory to draw.
    let memory: LocalMLXWidgetMemory?
    var updatedAt: Date

    /// With `isLocked`, chat titles and project names are left out, whatever is passed.
    init(
        activeModelName: String?,
        modelStatus: String,
        isGenerating: Bool,
        lastTokensPerSecond: Double?,
        loadedModelMemoryBytes: Int?,
        recentConversations: [LocalMLXWidgetConversationSummary],
        pinnedConversations: [LocalMLXWidgetConversationSummary] = [],
        projects: [LocalMLXWidgetProject] = [],
        isLocked: Bool = false,
        memory: LocalMLXWidgetMemory? = nil,
        updatedAt: Date
    ) {
        self.activeModelName = activeModelName
        self.modelStatus = modelStatus
        self.isGenerating = isGenerating
        self.lastTokensPerSecond = lastTokensPerSecond
        self.loadedModelMemoryBytes = loadedModelMemoryBytes
        self.recentConversations = isLocked ? [] : recentConversations
        self.pinnedConversations = isLocked ? [] : pinnedConversations
        self.projects = isLocked ? [] : projects
        self.isLocked = isLocked
        self.memory = memory
        self.updatedAt = updatedAt
    }

    /// A snapshot written before pinned chats and projects were shared still reads.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        activeModelName = try values.decodeIfPresent(String.self, forKey: .activeModelName)
        modelStatus = try values.decode(String.self, forKey: .modelStatus)
        isGenerating = try values.decode(Bool.self, forKey: .isGenerating)
        lastTokensPerSecond = try values.decodeIfPresent(Double.self, forKey: .lastTokensPerSecond)
        loadedModelMemoryBytes = try values.decodeIfPresent(Int.self, forKey: .loadedModelMemoryBytes)
        recentConversations = try values.decode([LocalMLXWidgetConversationSummary].self, forKey: .recentConversations)
        pinnedConversations = try values.decodeIfPresent(
            [LocalMLXWidgetConversationSummary].self,
            forKey: .pinnedConversations
        ) ?? []
        projects = try values.decodeIfPresent([LocalMLXWidgetProject].self, forKey: .projects) ?? []
        isLocked = try values.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false
        memory = try values.decodeIfPresent(LocalMLXWidgetMemory.self, forKey: .memory)
        updatedAt = try values.decode(Date.self, forKey: .updatedAt)
    }

    var staleDate: Date { updatedAt.addingTimeInterval(Self.staleInterval) }

    func isStale(at date: Date) -> Bool { date >= staleDate }

    /// Now, and the moment the measures become old, so a widget can say so without the app.
    static func timelineDates(for snapshot: Self?, from now: Date) -> [Date] {
        guard let staleDate = snapshot?.staleDate, staleDate > now else { return [now] }
        return [now, staleDate]
    }

    /// Whether writing this snapshot over `existing` tells the widgets anything new.
    func supersedes(_ existing: Self) -> Bool {
        var unchanged = self
        unchanged.updatedAt = existing.updatedAt
        return unchanged != existing
            || updatedAt.timeIntervalSince(existing.updatedAt) >= Self.refreshInterval
    }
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
        if let existing = load(), !snapshot.supersedes(existing) { return }
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        sharedDefaults().set(data, forKey: LocalMLXWidgetSnapshot.storageKey)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
