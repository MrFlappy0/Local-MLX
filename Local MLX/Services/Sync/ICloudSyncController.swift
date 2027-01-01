import Foundation
import Observation

/// One finished sync, kept for the activity list in Settings.
nonisolated struct ICloudSyncRecord: Codable, Equatable, Identifiable, Sendable {
    var id: Date { date }
    let date: Date
    let imported: Int
    let uploaded: Int
    let deleted: Int
    let conflictCopies: Int

    var changedSomething: Bool { imported + uploaded + deleted + conflictCopies > 0 }
}

nonisolated enum ICloudSyncPreferenceKeys {
    static let enabled = "localMLX.iCloudSyncEnabled"
    /// Added data categories are opt-in: turning sync on never starts uploading them by itself.
    static let skills = "localMLX.iCloudSyncSkills"
    static let preferences = "localMLX.iCloudSyncPreferences"
    static let memory = "localMLX.iCloudSyncMemory"
    static let preferencesSnapshot = "localMLX.iCloudPreferencesSnapshot"
    static let history = "localMLX.iCloudSyncHistory"
    static let pendingDeletions = "localMLX.iCloudPendingDeletions"
}

/// Owns everything about iCloud sync: what is being synced, its state and its history.
@MainActor
@Observable
final class ICloudSyncController {
    static let historyLimit = 8

    private(set) var availability: iCloudSyncAvailability = .containerUnavailable
    private(set) var isSyncing = false
    private(set) var lastSyncDate: Date?
    private(set) var lastMessage: String?
    private(set) var lastConflictCount = 0
    private(set) var conversationCount: Int?
    private(set) var history: [ICloudSyncRecord] = []
    /// A wait, not a failure: iCloud is still downloading.
    private(set) var isWaitingForDownloads = false
    private(set) var error: String?

    @ObservationIgnored private let service: iCloudConversationSyncService
    @ObservationIgnored private let conversationStore: LocalConversationStore
    @ObservationIgnored private let generationSettings: GenerationSettingsStore
    @ObservationIgnored private let chatViewModel: LocalChatViewModel
    @ObservationIgnored private let dependencies: AppDependencies
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var needsAnotherSync = false
    @ObservationIgnored private var downloadRetries = 0
    @ObservationIgnored private lazy var remoteChangeMonitor = iCloudRemoteChangeMonitor { [weak self] in
        await self?.syncIfEnabled()
    }

    var isEnabled: Bool { defaults.bool(forKey: ICloudSyncPreferenceKeys.enabled) }

    init(
        service: iCloudConversationSyncService,
        conversationStore: LocalConversationStore,
        generationSettings: GenerationSettingsStore,
        chatViewModel: LocalChatViewModel,
        dependencies: AppDependencies,
        defaults: UserDefaults = .standard
    ) {
        self.service = service
        self.conversationStore = conversationStore
        self.generationSettings = generationSettings
        self.chatViewModel = chatViewModel
        self.dependencies = dependencies
        self.defaults = defaults
        if let data = defaults.data(forKey: ICloudSyncPreferenceKeys.history),
           let records = try? JSONDecoder().decode([ICloudSyncRecord].self, from: data) {
            history = records
            lastSyncDate = records.first?.date
        }
    }

    func refreshAvailability() async {
        availability = await service.availability()
    }

    /// Automatic sync, used at launch, when the app becomes active or iCloud reports a change.
    func syncIfEnabled() async {
        guard isEnabled else { return }
        guard !isSyncing else {
            needsAnotherSync = true
            return
        }
        await syncNow()
    }

    func syncNow() async {
        guard !isSyncing else { return }
        // A half-written reply would be taken for a diverging edit and copied.
        guard !chatViewModel.isGenerating else {
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(5))
                await self?.syncIfEnabled()
            }
            return
        }
        isSyncing = true
        error = nil
        availability = await service.availability()
        if availability == .available, isEnabled {
            remoteChangeMonitor.start()
        }

        do {
            try await sendPendingDeletions()
            let summary = try await service.sync(with: conversationStore)
            _ = try await service.syncCustomPrompts(with: dependencies.promptStore)
            if defaults.bool(forKey: ICloudSyncPreferenceKeys.skills) {
                if try await service.syncCustomSkills(with: dependencies.skillStore) {
                    await chatViewModel.refreshSkills()
                }
            }
            let syncsMemory = defaults.bool(forKey: ICloudSyncPreferenceKeys.memory)
            if syncsMemory {
                try await service.syncMemories(with: dependencies.memoryStore)
            }
            try await service.syncProjectMemory(with: dependencies.memoryStore, includingFacts: syncsMemory)
            await chatViewModel.refreshMemories()
            if defaults.bool(forKey: ICloudSyncPreferenceKeys.preferences) {
                try await syncPreferences()
            }
            record(summary)
            isWaitingForDownloads = false
            downloadRetries = 0
            await chatViewModel.refreshRecentConversations()
            await chatViewModel.reconcileOpenConversation(afterDeletions: summary.deletedCount > 0)
        } catch iCloudSyncError.remoteConversationsDownloading {
            isWaitingForDownloads = true
            retryAfterDownload()
        } catch {
            isWaitingForDownloads = false
            self.error = error.localizedDescription
        }
        isSyncing = false
        if needsAnotherSync {
            needsAnotherSync = false
            await syncIfEnabled()
        }
    }

    func push(_ conversation: LocalConversation, replacing baseline: Date? = nil) async {
        do {
            if try await !service.pushConversation(conversation, replacing: baseline) {
                await syncIfEnabled()
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Deletes in iCloud now when sync is on; otherwise, or on failure, keeps the deletion for later.
    func deleteRemoteConversation(id: UUID) async throws {
        var pending = pendingDeletions
        pending[id.uuidString] = .now
        defaults.set(pending, forKey: ICloudSyncPreferenceKeys.pendingDeletions)
        guard isEnabled else { return }
        do {
            try await service.deleteRemoteConversation(id: id)
            forgetPendingDeletion(id.uuidString)
        } catch {
            self.error = error.localizedDescription
            throw error
        }
    }

    private var pendingDeletions: [String: Date] {
        defaults.dictionary(forKey: ICloudSyncPreferenceKeys.pendingDeletions) as? [String: Date] ?? [:]
    }

    private func forgetPendingDeletion(_ key: String) {
        var pending = pendingDeletions
        pending[key] = nil
        defaults.set(pending, forKey: ICloudSyncPreferenceKeys.pendingDeletions)
    }

    private func sendPendingDeletions() async throws {
        for (key, date) in pendingDeletions {
            if let id = UUID(uuidString: key) {
                try await service.deleteRemoteConversation(id: id, deletedAt: date)
            }
            forgetPendingDeletion(key)
        }
    }

    private func retryAfterDownload() {
        guard downloadRetries < 3 else {
            isWaitingForDownloads = false
            error = iCloudSyncError.remoteConversationsDownloading.localizedDescription
            downloadRetries = 0
            return
        }
        downloadRetries += 1
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            await self?.syncIfEnabled()
        }
    }

    private func record(_ summary: iCloudSyncSummary) {
        lastSyncDate = summary.syncedAt
        lastConflictCount = summary.conflictCopyCount
        conversationCount = summary.conversationCount
        let entry = ICloudSyncRecord(
            date: summary.syncedAt,
            imported: summary.importedCount,
            uploaded: summary.uploadedCount,
            deleted: summary.deletedCount,
            conflictCopies: summary.conflictCopyCount
        )
        lastMessage = Self.describe(entry)
        // Syncs that moved nothing would push real activity out of the short list.
        guard entry.changedSomething else { return }
        history = Array(([entry] + history).prefix(Self.historyLimit))
        defaults.set(try? JSONEncoder().encode(history), forKey: ICloudSyncPreferenceKeys.history)
    }

    static func describe(_ record: ICloudSyncRecord) -> String {
        guard record.changedSomething else { return localizedString("Everything is up to date") }
        var parts: [String] = []
        if record.imported > 0 { parts.append(localizedString("\(record.imported) received")) }
        if record.uploaded > 0 { parts.append(localizedString("\(record.uploaded) sent")) }
        if record.deleted > 0 { parts.append(localizedString("\(record.deleted) removed")) }
        if record.conflictCopies > 0 { parts.append(localizedString("\(record.conflictCopies) conflict copies")) }
        return parts.joined(separator: " · ")
    }

    // MARK: Preferences

    private func syncPreferences() async throws {
        let current = currentPreferences()
        let resolved = try await service.syncPreferences(local: current)
        if resolved != current {
            apply(resolved)
        }
        defaults.set(
            try? iCloudConversationSyncService.makeEncoder().encode(resolved),
            forKey: ICloudSyncPreferenceKeys.preferencesSnapshot
        )
    }

    private func currentPreferences() -> iCloudSyncedPreferences {
        let stored = defaults.data(forKey: ICloudSyncPreferenceKeys.preferencesSnapshot).flatMap {
            try? iCloudConversationSyncService.makeDecoder().decode(iCloudSyncedPreferences.self, from: $0)
        }
        var current = iCloudSyncedPreferences(
            updatedAt: stored?.updatedAt ?? Date(timeIntervalSince1970: 0),
            appearance: defaults.string(forKey: LocalMLXPreferenceKeys.appearance) ?? "system",
            interfaceLanguage: defaults.string(forKey: AppLanguage.storageKey) ?? "en",
            enableThinking: generationSettings.settings.enableThinking,
            autoUnloadIntervalSeconds: chatViewModel.autoUnloadIntervalSeconds
        )
        // Only a change made on this device since the last sync may win over iCloud.
        if let stored, stored != current {
            current.updatedAt = .now
        }
        return current
    }

    private func apply(_ preferences: iCloudSyncedPreferences) {
        defaults.set(preferences.appearance, forKey: LocalMLXPreferenceKeys.appearance)
        defaults.set(preferences.interfaceLanguage, forKey: AppLanguage.storageKey)
        generationSettings.setEnableThinking(preferences.enableThinking)
        chatViewModel.setAutoUnloadInterval(preferences.autoUnloadIntervalSeconds)
    }
}
