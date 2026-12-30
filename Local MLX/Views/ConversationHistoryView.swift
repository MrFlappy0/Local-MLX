import Observation
import SwiftUI
import UniformTypeIdentifiers

struct ConversationHistoryView: View {
    let store: LocalConversationStore
    let coordinator: AppCoordinator?
    let onOpenConversation: (ConversationSummary) -> Void

    @Environment(\.locale) private var locale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage(ICloudSyncPreferenceKeys.enabled) private var iCloudSyncEnabled = false

    @State private var conversations: [ConversationSummary] = []
    @State private var searchText = ""
    @State private var selectedFilter: HistoryFilter = .all
    @State private var isLoading = true
    @State private var conversationToRename: ConversationSummary?
    @State private var conversationToDelete: ConversationSummary?
    @State private var exportDocument: ConversationExportDocument?
    @State private var exportFilename = "Conversation.md"
    @State private var isFileExporterPresented = false
    @State private var backupExportDocument: ConversationBackupExportDocument?
    @State private var backupExportFilename = "Local-MLX-Conversations"
    @State private var backupExportConversationCount = 0
    @State private var backupExportQuarantinedFileCount = 0
    @State private var isBackupExporterPresented = false
    @State private var isBackupImporterPresented = false
    #if os(macOS)
    @State private var isHistoryFolderImporterPresented = false
    @State private var historyFolderPath = ""
    @State private var isCustomHistoryStorage = false
    @State private var isChangingHistoryStorage = false
    #endif
    @State private var noticeTone: LocalMLXNoticeTone = .info
    @State private var noticeMessage: String?

    init(
        store: LocalConversationStore,
        coordinator: AppCoordinator? = nil,
        onOpenConversation: @escaping (ConversationSummary) -> Void
    ) {
        self.store = store
        self.coordinator = coordinator
        self.onOpenConversation = onOpenConversation
    }

    private var availableProjects: [String] {
        let names = Set(conversations.compactMap(\.normalizedProjectName))
        return names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private var conflictCount: Int {
        conversations.filter { $0.syncConflictOriginalID != nil }.count
    }

    private var filteredConversations: [ConversationSummary] {
        conversations.filter { conversation in
            // "All" and "Pinned" leave archived chats out; a search still finds them.
            if searchText.isEmpty, conversation.archived, selectedFilter == .all || selectedFilter == .pinned { return false }
            switch selectedFilter {
            case .all:
                return true
            case .archived:
                return conversation.archived
            case .pinned:
                return conversation.pinned
            case .conflicts:
                return conversation.syncConflictOriginalID != nil
            case .project(let projectName):
                return conversation.normalizedProjectName == projectName
            }
        }
    }

    private var horizontalInset: CGFloat {
        horizontalSizeClass == .compact ? LocalMLXTheme.Spacing.lg : LocalMLXTheme.Spacing.xl
    }

    var body: some View {
        let visibleConversations = filteredConversations
        List {
            Section {
                headerView
                    .padding(.top, 16)

                if iCloudSyncEnabled, let coordinator {
                    ConversationHistorySyncStatus(coordinator: coordinator) {
                        await reloadHistory()
                    }
                }

                if let noticeMessage {
                    LocalMLXInlineNotice(
                        tone: noticeTone,
                        message: noticeMessage,
                        onDismiss: { self.noticeMessage = nil }
                    )
                }

                if !conversations.isEmpty || selectedFilter != .all {
                    ConversationHistoryFilterBar(
                        selectedFilter: $selectedFilter,
                        conflictCount: conflictCount,
                        archivedCount: conversations.filter(\.archived).count,
                        availableProjects: availableProjects
                    )
                }
            }
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 0, leading: horizontalInset, bottom: 8, trailing: horizontalInset))

            ForEach(visibleConversations) { conversation in
                historyRow(conversation)
            }

            if isLoading && conversations.isEmpty {
                ProgressView("Loading History")
                    .frame(maxWidth: .infinity, minHeight: 240)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            } else if visibleConversations.isEmpty {
                emptyState
                    .frame(maxWidth: .infinity, minHeight: 240)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .buttonStyle(.borderless)
        .frame(maxWidth: LocalMLXTheme.wideContentWidth, maxHeight: .infinity, alignment: .topLeading)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LocalMLXTheme.canvasBackground)
        .localizedNavigationTitle("History")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                backupAndStorageMenu
            }
        }
        .searchable(text: $searchText, prompt: "Search conversations")
        .task(id: searchText) {
            if !searchText.isEmpty {
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled else { return }
            }
            await reloadHistory()
        }
        .task {
            await coordinator?.sync.refreshAvailability()
        }
        .sheet(item: $conversationToRename) { conversation in
            RenameConversationSheet(title: conversation.title) { newTitle in
                Task { await rename(conversation, to: newTitle) }
            }
        }
        .confirmationDialog(
            "Delete this conversation?",
            isPresented: Binding(
                get: { conversationToDelete != nil },
                set: { if !$0 { conversationToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let conversation = conversationToDelete, !conversation.archived {
                Button("Archive") {
                    Task { await toggleArchive(conversation) }
                    conversationToDelete = nil
                }
            }
            Button("Delete", role: .destructive) {
                guard let conversation = conversationToDelete else { return }
                Task { await delete(conversation) }
                self.conversationToDelete = nil
            }
            Button("Cancel", role: .cancel) { conversationToDelete = nil }
        } message: {
            Text(conversationToDelete?.title ?? "")
        }
        .background {
            // SwiftUI opens only one exporter per view, so this one has its own.
            Color.clear
                .fileExporter(
                    isPresented: $isFileExporterPresented,
                    document: exportDocument,
                    contentType: exportDocument?.contentType ?? .markdown,
                    defaultFilename: exportFilename
                ) { result in
                    if case .failure(let error) = result {
                        presentNotice(error.localizedDescription, tone: .error)
                    }
                    exportDocument = nil
                }
        }
        .fileExporter(
            isPresented: $isBackupExporterPresented,
            document: backupExportDocument,
            contentType: .json,
            defaultFilename: backupExportFilename
        ) { result in
            switch result {
            case .success:
                var message = localizedString(
                    "Backup saved with \(backupExportConversationCount) conversation(s).",
                    locale: locale
                )
                if backupExportQuarantinedFileCount > 0 {
                    message += " " + localizedString(
                        "It excludes \(backupExportQuarantinedFileCount) damaged history file(s) preserved in Quarantine.",
                        locale: locale
                    )
                }
                presentNotice(message, tone: .success)
            case .failure(let error):
                presentNotice(error.localizedDescription, tone: .error)
            }
            backupExportDocument = nil
        }
        .fileImporter(
            isPresented: $isBackupImporterPresented,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                Task { await restoreBackup(from: url) }
            case .failure(let error):
                let nsError = error as NSError
                guard !(nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError) else {
                    return
                }
                presentNotice(error.localizedDescription, tone: .error)
            }
        }
        #if os(macOS)
        .background {
            Color.clear
                .fileImporter(
                    isPresented: $isHistoryFolderImporterPresented,
                    allowedContentTypes: [.folder],
                    allowsMultipleSelection: false
                ) { result in
                    switch result {
                    case .success(let urls):
                        guard let url = urls.first else { return }
                        Task { await changeHistoryFolder(to: url) }
                    case .failure(let error):
                        let nsError = error as NSError
                        guard !(nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError) else {
                            return
                        }
                        presentNotice(error.localizedDescription, tone: .error)
                    }
                }
        }
        #endif
    }

    private func historyRow(_ conversation: ConversationSummary) -> some View {
        ConversationHistoryRow(
            conversation: conversation,
            onOpen: { onOpenConversation(conversation) },
            onTogglePin: { Task { await togglePin(conversation) } },
            onRename: { conversationToRename = conversation },
            onToggleArchive: { Task { await toggleArchive(conversation) } },
            onDelete: { conversationToDelete = conversation },
            onExport: { format in Task { await prepareExport(for: conversation, as: format) } },
            onResolveConflictCopy: conversation.syncConflictOriginalID != nil
                ? { Task { await resolveConflictCopy(conversation) } }
                : nil
        )
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 2, leading: horizontalInset, bottom: 2, trailing: horizontalInset))
        .swipeActions(edge: .leading) {
            Button(
                conversation.pinned ? "Unpin" : "Pin",
                systemImage: conversation.pinned ? "pin.slash" : "pin"
            ) {
                Task { await togglePin(conversation) }
            }
            .tint(.orange)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            // No destructive role: the row must stay until the deletion is confirmed.
            Button("Delete", systemImage: "trash") {
                conversationToDelete = conversation
            }
            .tint(.red)
        }
    }

    private var headerView: some View {
        LocalMLXPageHeader(
            "History",
            subtitle: "Search saved conversations, resolve iCloud conflict copies, or export and restore local backups.",
            statusTitle: conversations.count == 1
                ? LocalizedStringKey("1 conversation")
                : LocalizedStringKey("\(conversations.count) conversations"),
            statusSymbol: "clock.arrow.circlepath"
        )
        .titleInNavigationBar()
    }

    private var backupAndStorageMenu: some View {
        Menu {
            Button("Export All Conversations", systemImage: "archivebox") {
                Task { await prepareBackupExport() }
            }
            Button("Restore from Backup", systemImage: "square.and.arrow.down") {
                isBackupImporterPresented = true
            }
            #if os(macOS)
            Divider()
            Menu("History Storage", systemImage: "externaldrive") {
                Button("Choose History Folder", systemImage: "folder") {
                    isHistoryFolderImporterPresented = true
                }
                .disabled(isChangingHistoryStorage)
                if isCustomHistoryStorage {
                    Button("Use Default History Folder", systemImage: "arrow.uturn.backward") {
                        Task { await changeHistoryFolder(to: nil) }
                    }
                    .disabled(isChangingHistoryStorage)
                }
                if isChangingHistoryStorage {
                    Label("Moving Conversation History", systemImage: "arrow.triangle.2.circlepath")
                }
                if !historyFolderPath.isEmpty {
                    Divider()
                    Text("Current Folder")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(historyFolderPath)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .help(historyFolderPath)
                }
            }
            #endif
        } label: {
            Label("Backup and Restore", systemImage: "archivebox")
        }
        .help("Export or restore all local conversations.")
    }

    /// The list is empty only because every chat is archived.
    private var isEverythingArchived: Bool {
        searchText.isEmpty && selectedFilter == .all && !conversations.isEmpty && conversations.allSatisfy(\.archived)
    }

    private var emptyState: some View {
        LocalMLXEmptyState(
            title: conversations.isEmpty
                ? (searchText.isEmpty ? "No Conversations Yet" : "No Matching Conversations")
                : (isEverythingArchived ? "All Conversations Are Archived" : "No Conversations in This Filter"),
            message: conversations.isEmpty
                ? (searchText.isEmpty
                    ? "Your saved local conversations will appear here."
                    : "Try a different title, model name, or message.")
                : (isEverythingArchived ? "Open the Archived filter to see them." : "Clear the active filter to view all saved conversations.")
        ) {
            if isEverythingArchived {
                Button("Show Archived") {
                    selectedFilter = .archived
                }
                .buttonStyle(.bordered)
            } else if selectedFilter != .all {
                Button("Show All Conversations") {
                    selectedFilter = .all
                }
                .buttonStyle(.bordered)
            } else if conversations.isEmpty && searchText.isEmpty {
                Button {
                    isBackupImporterPresented = true
                } label: {
                    Label("Restore Backup", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func reloadHistory() async {
        isLoading = true
        do {
            let snapshot = try await store.search(searchText)
            guard !Task.isCancelled else { return }
            conversations = snapshot.conversations
            isLoading = false
            #if os(macOS)
            let rootURL = try await store.storageRootURL()
            historyFolderPath = rootURL.path
            isCustomHistoryStorage = await store.usesCustomStorageFolder()
            #endif
            if snapshot.recoveredCorruptFiles > 0 {
                presentNotice(
                    localizedString(
                        "Local MLX moved \(snapshot.recoveredCorruptFiles) damaged history file(s) to the Quarantine folder. The original files were preserved.",
                        locale: locale
                    ),
                    tone: .warning
                )
            }
        } catch {
            guard !Task.isCancelled else { return }
            isLoading = false
            presentNotice(error.localizedDescription, tone: .error)
        }
    }

    #if os(macOS)
    private func changeHistoryFolder(to folder: URL?) async {
        guard !isChangingHistoryStorage else { return }
        isChangingHistoryStorage = true
        defer { isChangingHistoryStorage = false }

        do {
            let rootURL = try await store.changeStorageFolder(to: folder)
            await reloadHistory()
            historyFolderPath = rootURL.path
            isCustomHistoryStorage = folder != nil
            presentNotice(
                localizedString(
                    "History is now stored in \(rootURL.path). The previous history remains in place, and model files stay in their separate library.",
                    locale: locale
                ),
                tone: .success
            )
        } catch {
            presentNotice(error.localizedDescription, tone: .error)
        }
    }
    #endif

    private func rename(_ conversation: ConversationSummary, to title: String) async {
        await apply { await $0.renameConversation(conversation, to: title) }
    }

    private func togglePin(_ conversation: ConversationSummary) async {
        await apply { await $0.togglePin(for: conversation) }
    }

    private func toggleArchive(_ conversation: ConversationSummary) async {
        await apply { await $0.setArchived(!conversation.archived, for: conversation) }
    }

    private func resolveConflictCopy(_ conversation: ConversationSummary) async {
        guard await apply({ await $0.resolveConflictCopy(conversation) }) else { return }
        presentNotice(
            localizedString("\"\(conversation.title)\" is now kept as a standalone conversation.", locale: locale),
            tone: .success
        )
    }

    private func delete(_ conversation: ConversationSummary) async {
        await apply { await $0.deleteConversation(conversation) }
    }

    /// Changes history through the view model, which keeps the open chat, the sidebar, widgets and
    /// iCloud in step, and shows its failure here. Returns false when the change failed.
    @discardableResult
    private func apply(_ change: (LocalChatViewModel) async -> Void) async -> Bool {
        guard let viewModel = coordinator?.chatViewModel else { return false }
        viewModel.clearError()
        await change(viewModel)
        let failure = viewModel.errorMessage
        viewModel.clearError()
        await reloadHistory()
        guard let failure else { return true }
        presentNotice(failure, tone: .error)
        return false
    }

    private func prepareExport(for conversation: ConversationSummary, as format: ExportFormat) async {
        do {
            let data = try await store.export(id: conversation.id, as: format)
            exportDocument = ConversationExportDocument(data: data, contentType: format.contentType)
            exportFilename = ConversationExport.filename(conversation.title, format: format)
            isFileExporterPresented = true
        } catch {
            presentNotice(error.localizedDescription, tone: .error)
        }
    }

    private func prepareBackupExport() async {
        do {
            let backup = try await store.exportBackup()
            backupExportDocument = ConversationBackupExportDocument(data: backup.data)
            backupExportConversationCount = backup.conversationCount
            backupExportQuarantinedFileCount = backup.quarantinedFileCount
            backupExportFilename = Self.backupFilename(for: .now)
            isBackupExporterPresented = true
        } catch {
            presentNotice(error.localizedDescription, tone: .error)
        }
    }

    private func restoreBackup(from url: URL) async {
        do {
            // With sync on, restored chats are dated now so an earlier deletion does not remove them again.
            let syncs = UserDefaults.standard.bool(forKey: ICloudSyncPreferenceKeys.enabled)
            let result = try await store.importBackup(from: url, datingRestoredChats: syncs ? .now : nil)
            await reloadHistory()
            var message = localizedString(
                "Restored \(result.importedCount) conversation(s).",
                locale: locale
            )
            if result.skippedDuplicateCount > 0 {
                message += " " + localizedString(
                    "Skipped \(result.skippedDuplicateCount) conversation(s) already in this history.",
                    locale: locale
                )
            }
            if result.reassignedIdentityCount > 0 {
                message += " " + localizedString(
                    "\(result.reassignedIdentityCount) conflicting conversation ID(s) were assigned new IDs and titles.",
                    locale: locale
                )
            }
            presentNotice(message, tone: .success)
        } catch {
            presentNotice(error.localizedDescription, tone: .error)
        }
    }

    private func presentNotice(_ message: String, tone: LocalMLXNoticeTone = .info) {
        noticeTone = tone
        noticeMessage = message
    }

    private static func backupFilename(for date: Date) -> String {
        "Local-MLX-Conversations-\(date.formatted(.iso8601.year().month().day()))"
    }
}
