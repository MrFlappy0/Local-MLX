import CoreSpotlight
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

    var documentHandoff: ChatWorkspaceHandoff?
    var pendingPromptDraft: String?
    let composer = ComposerModel()
    let comparison = ModelComparisonViewModel()
    var isCommandPalettePresented = false
    var isShortcutsHelpPresented = false
    var isInspectorPresented = false
    var isFirstLaunchPresentationPresented = false
    var composerFocusRequestCount = 0

    func focusComposer() {
        selectedSection = .chat
        composerFocusRequestCount += 1
    }

    let sync: ICloudSyncController

    @ObservationIgnored
    nonisolated(unsafe) private var stopNotificationObserver: NSObjectProtocol?

    @ObservationIgnored
    nonisolated(unsafe) private var newChatNotificationObserver: NSObjectProtocol?

    deinit {
        if let stopNotificationObserver {
            NotificationCenter.default.removeObserver(stopNotificationObserver)
        }
        if let newChatNotificationObserver {
            NotificationCenter.default.removeObserver(newChatNotificationObserver)
        }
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
        ResponseSpeechCoordinator.shared.onWillSpeak = { [weak speechInput] in
            speechInput?.cancelListening()
        }
        sync = ICloudSyncController(
            service: iCloudSyncService,
            conversationStore: conversationStore,
            generationSettings: generationSettings,
            chatViewModel: chatViewModel
        )

        chatViewModel.onConversationSaved = { [weak self] conversation in
            guard UserDefaults.standard.bool(forKey: ICloudSyncPreferenceKeys.enabled), let self else { return }
            await self.sync.push(conversation, replacing: self.chatViewModel.saveBaselines[conversation.id])
        }
        chatViewModel.onConversationDeleted = { [weak self] id in
            try await self?.sync.deleteRemoteConversation(id: id)
        }

        newChatNotificationObserver = NotificationCenter.default.addObserver(
            forName: .localMLXNewChatRequested,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.startNewConversation()
            }
        }
    }

    func startupSync() async {
        await sync.refreshAvailability()
        await chatViewModel.refreshRecentConversations()
        await chatViewModel.refreshSkills()
        await chatViewModel.refreshMemorySnapshot()

        if sync.availability == .available {
            await sync.syncIfEnabled()
        }
    }

    func syncMutationFromHistory(_ conversation: LocalConversation) async {
        await chatViewModel.refreshRecentConversations()
        guard sync.isEnabled else { return }
        await sync.push(conversation)
    }

    func syncDeletionFromHistory(id: UUID) async -> String? {
        await chatViewModel.refreshRecentConversations()
        if chatViewModel.activeConversationID == id {
            await chatViewModel.newConversation(discardingCurrent: true)
        }
        do {
            try await sync.deleteRemoteConversation(id: id)
            return nil
        } catch {
            return error.localizedDescription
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

    /// Selects a model from the menu bar and loads it right away.
    func useModel(_ model: LocalModel) async {
        guard !chatViewModel.isGenerating, !chatViewModel.isLoadingModel else { return }
        modelLibrary.selectModel(model)
        if chatViewModel.loadedModelID != model.id {
            await load(model)
        }
    }

    @discardableResult
    private func load(_ model: LocalModel) async -> Bool {
        do {
            let directoryURL = try await modelLibrary.directoryURL(for: model)
            await chatViewModel.load(
                modelID: model.id,
                name: model.name,
                directoryURL: directoryURL,
                kind: model.kind,
                performanceProfile: generationSettings.settings.performanceProfile
            )
            return chatViewModel.loadedModelID == model.id
        } catch {
            modelLibrary.report(error)
            return false
        }
    }

    func sendQuickPromptFromMenuBar(_ prompt: String) async {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        selectedSection = .chat

        if let model = modelLibrary.selectedModel, chatViewModel.loadedModelID != model.id {
            guard await load(model) else { return }
        }

        await chatViewModel.send(trimmed, settings: generationSettings.settings)
    }

    /// Writes every chat to the chosen Markdown folder and returns how many were written.
    func exportChatsAsMarkdown() async throws -> Int {
        guard let folder = MarkdownFolderExport.folder() else { return 0 }
        let conversations = try await conversationStore.load().conversations
        return try MarkdownFolderExport.write(conversations, to: folder)
    }

    /// Puts text left by the share extension into the composer, without sending it.
    func takeSharedText() {
        guard let text = LocalMLXShareInbox.take() else { return }
        pendingPromptDraft = ComposerModel.appending(text, to: pendingPromptDraft ?? "")
        selectedSection = .chat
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

    /// A chat picked in Spotlight opens like its `localmlx://conversation` link.
    func handleSpotlight(_ userActivity: NSUserActivity) {
        guard let id = userActivity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
              UUID(uuidString: id) != nil,
              let url = URL(string: "localmlx://conversation/\(id)")
        else { return }
        handleDeepLink(url)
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
                await sync.syncNow()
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
