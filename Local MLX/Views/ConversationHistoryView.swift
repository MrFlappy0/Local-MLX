import Observation
import SwiftUI
import UniformTypeIdentifiers

struct ConversationHistoryView: View {
    let store: LocalConversationStore
    let onOpenConversation: (LocalConversation) -> Void

    @Environment(\.locale) private var locale
    @State private var conversations: [LocalConversation] = []
    @State private var searchText = ""
    @State private var isLoading = true
    @State private var conversationToRename: LocalConversation?
    @State private var conversationToDelete: LocalConversation?
    @State private var exportDocument: ConversationMarkdownExportDocument?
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
    @State private var historyNotice: String?
    @State private var isHistoryNoticePresented = false

    var body: some View {
        List {
            ForEach(conversations) { conversation in
                ConversationHistoryRow(
                    conversation: conversation,
                    onOpen: { onOpenConversation(conversation) },
                    onRename: { conversationToRename = conversation },
                    onDelete: { conversationToDelete = conversation },
                    onExport: { Task { await prepareExport(for: conversation) } }
                )
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .frame(maxWidth: LocalMLXTheme.contentWidth)
        .frame(maxWidth: .infinity)
        .overlay {
            if isLoading && conversations.isEmpty {
                ProgressView("Loading History")
            } else if conversations.isEmpty {
                emptyState
            }
        }
        .navigationTitle("History")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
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
        }
        .searchable(text: $searchText, prompt: "Search conversations")
        .task(id: searchText) {
            await reloadHistory()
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
            Button("Delete", role: .destructive) {
                guard let conversation = conversationToDelete else { return }
                Task { await delete(conversation) }
                self.conversationToDelete = nil
            }
            Button("Cancel", role: .cancel) { conversationToDelete = nil }
        } message: {
            Text(conversationToDelete?.title ?? "")
        }
        .fileExporter(
            isPresented: $isFileExporterPresented,
            document: exportDocument,
            contentType: .markdown,
            defaultFilename: exportFilename
        ) { result in
            if case .failure(let error) = result {
                presentNotice(error.localizedDescription)
            }
            exportDocument = nil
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
                presentNotice(message)
            case .failure(let error):
                presentNotice(error.localizedDescription)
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
                presentNotice(error.localizedDescription)
            }
        }
        #if os(macOS)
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
                presentNotice(error.localizedDescription)
            }
        }
        #endif
        .alert("History", isPresented: $isHistoryNoticePresented) {
            Button("OK", role: .cancel) { historyNotice = nil }
        } message: {
            Text(historyNotice ?? "")
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(
                searchText.isEmpty ? "No Conversations Yet" : "No Matching Conversations",
                systemImage: searchText.isEmpty ? "bubble.left.and.bubble.right" : "magnifyingglass"
            )
        } description: {
            Text(
                searchText.isEmpty
                    ? "Your saved local conversations will appear here."
                    : "Try a different title, model name, or message."
            )
        } actions: {
            if searchText.isEmpty {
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
                    )
                )
            }
        } catch {
            guard !Task.isCancelled else { return }
            isLoading = false
            presentNotice(error.localizedDescription)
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
                )
            )
        } catch {
            presentNotice(error.localizedDescription)
        }
    }
    #endif

    private func rename(_ conversation: LocalConversation, to title: String) async {
        do {
            _ = try await store.rename(id: conversation.id, to: title)
            await reloadHistory()
        } catch {
            presentNotice(error.localizedDescription)
        }
    }

    private func delete(_ conversation: LocalConversation) async {
        do {
            let snapshot = try await store.delete(id: conversation.id)
            conversations = try await store.search(searchText).conversations
            if snapshot.recoveredCorruptFiles > 0 {
                presentNotice(
                    String(
                        localized: "Local MLX moved damaged history files to the Quarantine folder. The original files were preserved."
                    )
                )
            }
        } catch {
            presentNotice(error.localizedDescription)
        }
    }

    private func prepareExport(for conversation: LocalConversation) async {
        do {
            let markdown = try await store.exportMarkdown(id: conversation.id)
            exportDocument = ConversationMarkdownExportDocument(text: markdown)
            exportFilename = Self.exportFilename(for: conversation.title)
            isFileExporterPresented = true
        } catch {
            presentNotice(error.localizedDescription)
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
            presentNotice(error.localizedDescription)
        }
    }

    private func restoreBackup(from url: URL) async {
        do {
            let result = try await store.importBackup(from: url)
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
            presentNotice(message)
        } catch {
            presentNotice(error.localizedDescription)
        }
    }

    private func presentNotice(_ message: String) {
        historyNotice = message
        isHistoryNoticePresented = true
    }

    private static func exportFilename(for title: String) -> String {
        let allowedCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -_"))
        let safeTitle = String(title.unicodeScalars.map { allowedCharacters.contains($0) ? Character($0) : "-" })
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let stem = safeTitle.isEmpty ? "Conversation" : safeTitle
        return "\(stem).md"
    }

    private static func backupFilename(for date: Date) -> String {
        "Local-MLX-Conversations-\(date.formatted(.iso8601.year().month().day()))"
    }
}

private struct ConversationHistoryRow: View {
    let conversation: LocalConversation
    let onOpen: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void
    let onExport: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onOpen) {
                HStack(spacing: 13) {
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(LocalMLXTheme.accent)
                        .frame(width: 42, height: 42)
                        .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    VStack(alignment: .leading, spacing: 5) {
                        Text(conversation.title)
                            .font(.headline)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Text(conversation.preview)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)

                        HStack(spacing: 8) {
                            Text(conversation.modelName ?? "Local MLX")
                            Text("·")
                            Text(conversation.updatedAt.formatted(date: .abbreviated, time: .shortened))
                        }
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                    }

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHint("Open this local conversation.")

            Menu {
                Button("Rename", systemImage: "pencil", action: onRename)
                Button("Export as Markdown", systemImage: "square.and.arrow.up", action: onExport)
                Divider()
                Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .accessibilityLabel("Conversation actions")
        }
        .padding(10)
        .localMLXSurface(cornerRadius: 16)
        .contextMenu {
            Button("Rename", systemImage: "pencil", action: onRename)
            Button("Export as Markdown", systemImage: "square.and.arrow.up", action: onExport)
            Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
        }
    }
}

private struct RenameConversationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    let onSave: (String) -> Void

    init(title: String, onSave: @escaping (String) -> Void) {
        _title = State(initialValue: title)
        self.onSave = onSave
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Rename Conversation")
                .font(.title2.weight(.semibold))

            TextField("Conversation title", text: $title)
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(LocalMLXTheme.accent)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        #if os(macOS)
        .frame(minWidth: 340)
        #endif
    }

    private func save() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }
        onSave(trimmedTitle)
        dismiss()
    }
}

@Observable
final class ConversationMarkdownExportDocument: WritableDocument {
    static let writableContentTypes = [UTType.markdown]

    var text: String

    init(text: String) {
        self.text = text
    }

    nonisolated func writer(configuration: sending WriteConfiguration) -> sending FileWrapperDocumentWriter<String> {
        FileWrapperDocumentWriter(configuration) { text, _ in
            FileWrapper(regularFileWithContents: Data(text.utf8))
        }
    }

    @MainActor
    func snapshot(contentType: UTType) async throws -> sending String {
        text
    }
}

@Observable
final class ConversationBackupExportDocument: WritableDocument {
    static let writableContentTypes = [UTType.json]

    var data: Data

    init(data: Data) {
        self.data = data
    }

    nonisolated func writer(configuration: sending WriteConfiguration) -> sending FileWrapperDocumentWriter<Data> {
        FileWrapperDocumentWriter(configuration) { data, _ in
            FileWrapper(regularFileWithContents: data)
        }
    }

    @MainActor
    func snapshot(contentType: UTType) async throws -> sending Data {
        data
    }
}
