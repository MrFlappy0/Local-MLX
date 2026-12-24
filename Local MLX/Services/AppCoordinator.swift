import Foundation
import Observation
import SwiftUI

enum LocalMLXHandoff {
    static let conversationActivityType = "com.theonoel.LocalMLX.conversation"
    static let conversationIDKey = "conversationID"
    static let conversationTitleKey = "conversationTitle"
}

nonisolated struct HandoffConversationPayload: Equatable, Sendable {
    let id: UUID
    let title: String
}

enum AppSection: Hashable {
    case chat
    case discover
    case compare
    case models
    case documents
    case skills
    case history
    case settings
    case settingsGeneration
    case settingsLocalAPI

    /// Sections shown inside the settings shell, where the sidebar lists settings instead of chats.
    var isSettingsArea: Bool {
        switch self {
        case .chat, .compare, .history: false
        case .discover, .models, .documents, .skills, .settings, .settingsGeneration, .settingsLocalAPI: true
        }
    }
}

@MainActor
@Observable
final class AppCoordinator {
    var selectedSection: AppSection? = .chat
    var settingsCategory: SettingsCategory = .general
    let modelLibrary: LocalModelLibrary
    /// App-lifetime, so a download keeps its progress and cancellation when its screen closes.
    let modelCenter = ModelCenterViewModel()
    let conversationStore: LocalConversationStore
    let generationSettings: GenerationSettingsStore
    let chatViewModel: LocalChatViewModel
    let localAPIServer: LocalAPIServer
    let speechInput: OnDeviceSpeechInput
    let iCloudSyncService: iCloudConversationSyncService

    var documentHandoff: ChatWorkspaceHandoff?
    var pendingPromptDraft: String?
    var isCommandPalettePresented = false
    var isShortcutsHelpPresented = false
    var isInspectorPresented = false
    var isFirstLaunchPresentationPresented = false
    var composerFocusRequestCount = 0

    func focusComposer() {
        selectedSection = .chat
        composerFocusRequestCount += 1
    }

    private(set) var iCloudAvailability: iCloudSyncAvailability = .containerUnavailable
    private(set) var isSyncingICloud = false
    private(set) var lastICloudSyncDate: Date?
    private(set) var lastICloudSyncMessage: String?
    private(set) var lastICloudConflictCount = 0
    private(set) var lastICloudDeletedCount = 0
    private(set) var iCloudSyncError: String?

    @ObservationIgnored
    nonisolated(unsafe) private var stopNotificationObserver: NSObjectProtocol?

    deinit {
        if let stopNotificationObserver {
            NotificationCenter.default.removeObserver(stopNotificationObserver)
        }
    }

    @ObservationIgnored private var needsAnotherSync = false
    @ObservationIgnored private lazy var remoteChangeMonitor = iCloudRemoteChangeMonitor { [weak self] in
        await self?.syncIfEnabled()
    }

    init(
        modelLibrary: LocalModelLibrary = LocalModelLibrary(),
        conversationStore: LocalConversationStore = LocalConversationStore(),
        generationSettings: GenerationSettingsStore = GenerationSettingsStore(),
        chatViewModel: LocalChatViewModel? = nil,
        localAPIServer: LocalAPIServer = LocalAPIServer(),
        speechInput: OnDeviceSpeechInput = OnDeviceSpeechInput(),
        iCloudSyncService: iCloudConversationSyncService = iCloudConversationSyncService()
    ) {
        let chatViewModel = chatViewModel ?? LocalChatViewModel(conversationStore: conversationStore)

        stopNotificationObserver = NotificationCenter.default.addObserver(
            forName: .localMLXStopGenerationRequested,
            object: nil,
            queue: .main
        ) { [weak chatViewModel] _ in
            Task { @MainActor [weak chatViewModel] in
                await chatViewModel?.stopGeneration()
            }
        }

        localAPIServer.configure(
            modelProvider: { [weak chatViewModel] in
                // A model released after inactivity still serves: the request reloads it.
                let unloaded = chatViewModel?.unloadedModelRequest
                guard let id = chatViewModel?.loadedModelID ?? unloaded?.modelID,
                      id != LocalModel.appleIntelligenceID,
                      let name = chatViewModel?.loadedModelName ?? unloaded?.name
                else {
                    return nil
                }
                return LocalAPIModel(id: id.uuidString, name: name)
            },
            completionProvider: { [weak chatViewModel] messages, settings in
                guard let chatViewModel else {
                    throw LocalAPIServerError.providerUnavailable
                }
                return try await chatViewModel.streamExternalCompletion(
                    messages: messages,
                    settings: settings
                )
            },
            eventCompletionProvider: { [weak chatViewModel] messages, settings in
                guard let chatViewModel else {
                    throw LocalAPIServerError.providerUnavailable
                }
                return try await chatViewModel.streamExternalCompletionEvents(
                    messages: messages,
                    settings: settings
                )
            }
        )

        self.modelLibrary = modelLibrary
        self.conversationStore = conversationStore
        self.generationSettings = generationSettings
        self.chatViewModel = chatViewModel
        self.localAPIServer = localAPIServer
        self.speechInput = speechInput
        self.iCloudSyncService = iCloudSyncService

        chatViewModel.onConversationSaved = { [weak self] conversation in
            guard UserDefaults.standard.bool(forKey: "localMLX.iCloudSyncEnabled") else { return }
            await self?.pushSavedConversation(conversation)
        }
        chatViewModel.onConversationDeleted = { [weak self] id in
            guard UserDefaults.standard.bool(forKey: "localMLX.iCloudSyncEnabled") else { return }
            try await self?.deleteRemoteConversationFromChat(id: id)
        }
    }

    func startupSync() async {
        iCloudAvailability = await iCloudSyncService.availability()
        await chatViewModel.refreshRecentConversations()
        await chatViewModel.refreshSkills()
        await chatViewModel.refreshMemorySnapshot()

        if UserDefaults.standard.bool(forKey: "localMLX.iCloudSyncEnabled"),
           iCloudAvailability == .available {
            await syncICloudNow()
        }
    }

    func refreshICloudAvailability() async {
        iCloudAvailability = await iCloudSyncService.availability()
    }

    /// Automatic sync, used when the app becomes active or iCloud reports a change.
    func syncIfEnabled() async {
        guard UserDefaults.standard.bool(forKey: "localMLX.iCloudSyncEnabled") else { return }
        guard !isSyncingICloud else {
            needsAnotherSync = true
            return
        }
        await syncICloudNow()
    }

    func syncICloudNow() async {
        guard !isSyncingICloud else { return }
        isSyncingICloud = true
        iCloudSyncError = nil
        iCloudAvailability = await iCloudSyncService.availability()
        if iCloudAvailability == .available,
           UserDefaults.standard.bool(forKey: "localMLX.iCloudSyncEnabled") {
            remoteChangeMonitor.start()
        }

        do {
            let summary = try await iCloudSyncService.sync(with: conversationStore)
            _ = try await iCloudSyncService.syncCustomPrompts()
            lastICloudSyncDate = summary.syncedAt
            lastICloudConflictCount = summary.conflictCopyCount
            lastICloudDeletedCount = summary.deletedCount
            if summary.conflictCopyCount > 0 && summary.deletedCount > 0 {
                lastICloudSyncMessage = String(
                    localized: "Imported \(summary.importedCount), uploaded \(summary.uploadedCount), deleted \(summary.deletedCount), conflict copies \(summary.conflictCopyCount)"
                )
            } else if summary.conflictCopyCount > 0 {
                lastICloudSyncMessage = String(
                    localized: "Imported \(summary.importedCount), uploaded \(summary.uploadedCount), conflict copies \(summary.conflictCopyCount)"
                )
            } else if summary.deletedCount > 0 {
                lastICloudSyncMessage = String(
                    localized: "Imported \(summary.importedCount), uploaded \(summary.uploadedCount), deleted \(summary.deletedCount)"
                )
            } else {
                lastICloudSyncMessage = String(
                    localized: "Imported \(summary.importedCount), uploaded \(summary.uploadedCount)"
                )
            }
            await chatViewModel.refreshRecentConversations()
            await chatViewModel.reconcileOpenConversation(afterDeletions: summary.deletedCount > 0)
        } catch {
            iCloudSyncError = error.localizedDescription
        }
        isSyncingICloud = false
        if needsAnotherSync {
            needsAnotherSync = false
            await syncIfEnabled()
        }
    }

    func syncMutationFromHistory(_ conversation: LocalConversation) async {
        await chatViewModel.refreshRecentConversations()
        guard UserDefaults.standard.bool(forKey: "localMLX.iCloudSyncEnabled") else { return }
        await pushSavedConversation(conversation)
    }

    func syncDeletionFromHistory(id: UUID) async -> String? {
        await chatViewModel.refreshRecentConversations()
        if chatViewModel.activeConversationID == id {
            await chatViewModel.newConversation(discardingCurrent: true)
        }
        guard UserDefaults.standard.bool(forKey: "localMLX.iCloudSyncEnabled") else { return nil }
        do {
            try await iCloudSyncService.deleteRemoteConversation(id: id)
            return nil
        } catch {
            let message = error.localizedDescription
            iCloudSyncError = message
            return message
        }
    }

    private func pushSavedConversation(_ conversation: LocalConversation) async {
        do {
            try await iCloudSyncService.pushConversation(conversation)
        } catch {
            iCloudSyncError = error.localizedDescription
        }
    }

    private func deleteRemoteConversationFromChat(id: UUID) async throws {
        do {
            try await iCloudSyncService.deleteRemoteConversation(id: id)
        } catch {
            iCloudSyncError = error.localizedDescription
            throw error
        }
    }

    func openConversation(_ conversation: LocalConversation) {
        selectedSection = .chat
        if let modelID = conversation.modelID,
           let model = (modelLibrary.models + [.appleIntelligence]).first(where: { $0.id == modelID }) {
            modelLibrary.selectModel(model)
        }
        chatViewModel.queueRestore(conversation)
    }

    func startNewConversation() async {
        selectedSection = .chat
        await chatViewModel.newConversation()
    }

    func sendQuickPromptFromMenuBar(_ prompt: String) async {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        selectedSection = .chat

        if chatViewModel.loadedModelID == nil, let model = modelLibrary.selectedModel {
            do {
                let directoryURL = try await modelLibrary.directoryURL(for: model)
                await chatViewModel.load(
                    modelID: model.id,
                    name: model.name,
                    directoryURL: directoryURL,
                    kind: model.kind,
                    performanceProfile: generationSettings.settings.performanceProfile
                )
            } catch {
                modelLibrary.report(error)
                return
            }
        }

        await chatViewModel.send(trimmed, settings: generationSettings.settings)
    }

    func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "localmlx" else { return }
        let host = url.host?.lowercased() ?? ""
        switch host {
        case "new-chat":
            Task { await startNewConversation() }
        case "models":
            selectedSection = .models
        case "documents":
            selectedSection = .documents
        case "history":
            selectedSection = .history
        case "settings":
            selectedSection = .settings
        case "conversation":
            if let idString = url.pathComponents.dropFirst().first,
               let uuid = UUID(uuidString: idString) {
                Task {
                    do {
                        if let conversation = try await conversationStore.readConversation(id: uuid) {
                            openConversation(conversation)
                        } else {
                            selectedSection = .history
                        }
                    } catch {
                        selectedSection = .history
                        chatViewModel.reportError(Self.unreadableConversationMessage)
                    }
                }
            }
        default:
            selectedSection = .chat
        }
    }

    private static var unreadableConversationMessage: String {
        localizedString("The conversation could not be read. Its file may be damaged, so it was not opened.")
    }

    func handleUserActivity(_ userActivity: NSUserActivity) {
        guard userActivity.activityType == LocalMLXHandoff.conversationActivityType,
              let idString = userActivity.userInfo?[LocalMLXHandoff.conversationIDKey] as? String,
              let uuid = UUID(uuidString: idString)
        else { return }

        Task {
            do {
                if let local = try await conversationStore.readConversation(id: uuid) {
                    openConversation(local)
                    return
                }
            } catch {
                selectedSection = .history
                chatViewModel.reportError(Self.unreadableConversationMessage)
                return
            }

            if UserDefaults.standard.bool(forKey: "localMLX.iCloudSyncEnabled") {
                await syncICloudNow()
                if let synced = try? await conversationStore.readConversation(id: uuid) {
                    openConversation(synced)
                    return
                }
            }

            selectedSection = .history
            chatViewModel.reportError(
                localizedString("This conversation is not yet available on this device. Enable iCloud sync in Settings to continue conversations across devices.")
            )
        }
    }
}
