import CoreSpotlight
import Foundation
import Observation
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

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
    case voiceStudio
    case skills
    case history
    case settings
    case settingsGeneration
    case settingsLocalAPI

    /// Sections shown inside the settings shell, where the sidebar lists settings instead of chats.
    var isSettingsArea: Bool {
        switch self {
        case .chat, .compare, .history, .voiceStudio: false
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

    /// A quick action asked while the app is locked waits here until it is unlocked.
    private(set) var pendingQuickAction: LocalMLXQuickAction?
    @ObservationIgnored private(set) var quickActionTask: Task<Void, Never>?
    @ObservationIgnored private let appLock: AppLock

    /// Replaced by tests, which must not read the real clipboard or bring windows forward.
    @ObservationIgnored var readClipboard: @MainActor () -> String? = {
        #if canImport(UIKit)
        UIPasteboard.general.string
        #else
        NSPasteboard.general.string(forType: .string)
        #endif
    }
    @ObservationIgnored var showMainWindow: @MainActor () -> Void = {
        #if os(macOS)
        MainWindowPresenter.show()
        #endif
    }

    let sync: ICloudSyncController

    @ObservationIgnored
    nonisolated(unsafe) private var stopNotificationObserver: NSObjectProtocol?

    @ObservationIgnored
    nonisolated(unsafe) private var newChatNotificationObserver: NSObjectProtocol?

    @ObservationIgnored
    nonisolated(unsafe) private var quickActionObserver: NSObjectProtocol?

    @ObservationIgnored
    nonisolated(unsafe) private var defaultsObserver: NSObjectProtocol?

    @ObservationIgnored
    private var wasAppLockEnabled = UserDefaults.standard.bool(forKey: LocalMLXPreferenceKeys.appLockEnabled)

    deinit {
        if let quickActionObserver {
            NotificationCenter.default.removeObserver(quickActionObserver)
        }
        if let defaultsObserver {
            NotificationCenter.default.removeObserver(defaultsObserver)
        }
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
        dependencies: AppDependencies = .live,
        appLock: AppLock = .shared
    ) {
        self.appLock = appLock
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

        quickActionObserver = NotificationCenter.default.addObserver(
            forName: .localMLXQuickActionRequested,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let action = LocalMLXQuickAction(notification) else { return }
            Task { @MainActor [weak self] in
                await self?.performQuickAction(action)
            }
        }

        // Turning the app lock on must take the chat titles off the widgets at once.
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.republishWidgetsIfAppLockChanged()
            }
        }
    }

    private func republishWidgetsIfAppLockChanged() {
        let isEnabled = UserDefaults.standard.bool(forKey: LocalMLXPreferenceKeys.appLockEnabled)
        guard isEnabled != wasAppLockEnabled else { return }
        wasAppLockEnabled = isEnabled
        chatViewModel.publishWidgetSnapshot()
    }

    /// A button of a widget or control was tapped. Links never come here: an App Intent does.
    func performQuickAction(_ action: LocalMLXQuickAction) async {
        guard !holdIfLocked(action) else { return }
        isCommandPalettePresented = false
        isShortcutsHelpPresented = false
        selectedSection = .chat
        showMainWindow()

        switch action {
        case .talk:
            // At launch the models are still being read, and the conversation needs the chosen one.
            await waitBriefly { !modelLibrary.isLoading }
            await waitUntilActive()
            guard !holdIfLocked(action) else { return }
            isVoiceConversationPresented = true
        case .write:
            isVoiceConversationPresented = false
            await startNewConversation()
            await waitUntilActive()
            // A screen that is only appearing would miss the request for the keyboard.
            try? await Task.sleep(for: .milliseconds(400))
            focusComposer()
        case .summarizeClipboard:
            isVoiceConversationPresented = false
            await startNewConversation()
            // The clipboard can only be read by the app in front.
            await waitUntilActive()
            guard !holdIfLocked(action) else { return }
            putClipboardSummaryInComposer()
        }
    }

    /// Nothing is read, shown or run behind the lock screen. The last button tapped wins.
    private func holdIfLocked(_ action: LocalMLXQuickAction) -> Bool {
        guard appLock.isLocked else { return false }
        let isAlreadyWaiting = pendingQuickAction != nil
        pendingQuickAction = action
        if !isAlreadyWaiting {
            quickActionTask = Task { [weak self, appLock] in
                for await isLocked in Observations({ appLock.isLocked }) where !isLocked {
                    break
                }
                await self?.runPendingQuickAction()
            }
        }
        return true
    }

    private func runPendingQuickAction() async {
        guard let action = pendingQuickAction else { return }
        pendingQuickAction = nil
        await performQuickAction(action)
    }

    /// The request waits in the composer: nothing is sent until the person sends it.
    private func putClipboardSummaryInComposer() {
        let text = (readClipboard() ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            chatViewModel.reportError(localizedString("There is no text on the clipboard to summarize."))
            return
        }
        keepAsDraft(QuickTextAction.summarize.prompt(for: String(text.prefix(LocalMLXShareInbox.characterLimit))))
        focusComposer()
    }

    private func waitUntilActive() async {
        #if os(iOS)
        await waitBriefly { UIApplication.shared.applicationState == .active }
        #endif
    }

    /// Waits for `condition`, and gives up after a few seconds.
    private func waitBriefly(until condition: () -> Bool) async {
        for _ in 0..<50 {
            guard !condition() else { return }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    func startupSync() async {
        // What is on disk shows at once; iCloud can take a while to answer.
        await chatViewModel.refreshRecentConversations()
        await chatViewModel.refreshSkills()
        await chatViewModel.refreshMemorySnapshot()
        chatViewModel.publishWidgetSnapshot()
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

    /// Anything can open a URL: a link only shows a screen or a chat. It never sends a message,
    /// runs a model or reads the clipboard.
    func handleDeepLink(_ url: URL) {
        guard let link = LocalMLXDeepLink(url: url) else { return }
        switch link {
        case .chat:
            selectedSection = .chat
        case .newChat:
            Task { await startNewConversation() }
        case .models:
            selectedSection = .models
        case .documents:
            selectedSection = .documents
        case .history:
            selectedSection = .history
        case .settings:
            selectedSection = .settings
        case .conversation(let uuid):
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
