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
    var isVoiceConversationPresented = false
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
        iCloudSyncService: iCloudConversationSyncService = iCloudConversationSyncService(),
        dependencies: AppDependencies = .live
    ) {
        let chatViewModel = chatViewModel
            ?? LocalChatViewModel(conversationStore: conversationStore, dependencies: dependencies)

        // The app has one chat, so the coordinator is the one that answers a memory warning.
        PlatformRuntimeMonitor.shared.onMemoryWarning = { [weak chatViewModel] in
            Task { @MainActor [weak chatViewModel] in
                await chatViewModel?.handleMemoryWarning()
            }
        }
        #if os(macOS)
        PlatformRuntimeMonitor.shared.onMemoryPressure = { [weak chatViewModel] in
            Task { @MainActor [weak chatViewModel] in
                await chatViewModel?.releaseReclaimableMemory()
            }
        }
        #endif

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
            chatViewModel: chatViewModel,
            dependencies: dependencies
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
        // What is on disk shows at once; iCloud can take a while to answer.
        await chatViewModel.refreshRecentConversations()
        await chatViewModel.refreshSkills()
        await chatViewModel.refreshMemorySnapshot()
        await sync.refreshAvailability()

        if sync.availability == .available {
            await sync.syncIfEnabled()
        }
    }

    func openConversation(_ conversation: LocalConversation) {
        selectModel(of: conversation.modelID)
        chatViewModel.queueRestore(conversation)
    }

    /// Opens a chat picked in a list, reading its transcript from disk.
    func openConversation(_ summary: ConversationSummary) {
        selectModel(of: summary.modelID)
        chatViewModel.queueOpen(id: summary.id)
    }

    private func selectModel(of modelID: UUID?) {
        selectedSection = .chat
        if let modelID,
           let model = (modelLibrary.models + [.appleIntelligence]).first(where: { $0.id == modelID }) {
            modelLibrary.selectModel(model)
        }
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
            try await chatViewModel.load(model, from: modelLibrary, settings: generationSettings.settings)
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

        if !chatViewModel.isBusy, let model = modelLibrary.selectedModel, chatViewModel.loadedModelID != model.id {
            guard await load(model) else {
                keepAsDraft(trimmed)
                return
            }
        }

        // A question typed outside the chat is never dropped: it waits in the composer.
        guard !chatViewModel.isBusy, chatViewModel.loadedModelID != nil else {
            keepAsDraft(trimmed)
            return
        }
        await chatViewModel.send(trimmed, settings: generationSettings.settings)
    }

    private func keepAsDraft(_ text: String) {
        pendingPromptDraft = ComposerModel.appending(text, to: pendingPromptDraft ?? "")
    }

    /// Writes every chat to the chosen Markdown folder and returns how many were written.
    func exportChatsAsMarkdown() async throws -> Int {
        guard let folder = MarkdownFolderExport.folder() else { return 0 }
        let conversations = try await conversationStore.load().conversations
        return try await MarkdownFolderExport.writeOffTheMainActor(conversations, to: folder)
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

            if UserDefaults.standard.bool(forKey: ICloudSyncPreferenceKeys.enabled) {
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
