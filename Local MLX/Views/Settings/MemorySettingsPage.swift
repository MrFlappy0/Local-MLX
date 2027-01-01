import SwiftUI
import UniformTypeIdentifiers

struct MemorySettingsPage: View {
    let coordinator: AppCoordinator?

    @AppStorage(MemoryPreferenceKeys.enabled) private var isEnabled = true
    @AppStorage(MemoryPreferenceKeys.autoCapture) private var autoCapture = true
    @AppStorage(MarkdownFolderExport.autoKey) private var autoExport = false

    @State private var entries: [MemoryEntry] = []
    @State private var draft = ""
    @State private var searchText = ""
    @State private var selectedCategory: MemoryCategory?
    @State private var editedEntry: MemoryEntry?
    @State private var editedText = ""
    @State private var confirmsDeletingAll = false
    @State private var entryToForget: MemoryEntry?
    @State private var failure: String?
    @State private var isChoosingFolder = false
    @State private var folderName: String?
    @State private var exportStatus: String?

    private var store: LocalMemoryStore { .shared }

    var body: some View {
        SettingsForm {
            Section {
                SettingsPageHeader(.memory, detail: "What the assistant remembers from one chat to the next.")
            }

            Section {
                Toggle("Use memory in chats", isOn: $isEnabled)
                Toggle("Notice important facts automatically", isOn: $autoCapture)
                    .disabled(!isEnabled)
            } footer: {
                Text("Say \"remember that…\" to save a fact. Automatic capture uses Apple's on-device model. Passwords, keys and card numbers are never saved. Memory syncs with iCloud when iCloud sync is on.")
            }

            Section {
                HStack {
                    TextField("Add something to remember", text: $draft)
                        .onSubmit(add)
                    Button("Add", systemImage: "plus.circle.fill", action: add)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } footer: {
                if let failure {
                    Label(failure, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(LocalMLXTheme.warningTint)
                }
            }

            Section {
                if entries.count > 5 {
                    TextField("Search memories", text: $searchText)
                }
                if entries.count > 1 {
                    categoryBar
                }
                if entries.isEmpty {
                    Text("Nothing remembered yet.")
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                } else if visibleEntries.isEmpty {
                    Text("No matching memory.")
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                }
                ForEach(visibleEntries) { entry in
                    row(for: entry)
                }
                // Always offered: projects may keep facts when the shared list is empty.
                Button("Forget Everything", role: .destructive) { confirmsDeletingAll = true }
            } header: {
                Text("Remembered (\(entries.count))")
            } footer: {
                Text("Pinned facts and reply instructions go with every message. The others are chosen by how close they are to what you ask.")
            }

            Section {
                LabeledContent("Folder") {
                    Text(verbatim: folderName ?? "—")
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                }
                Button("Choose Folder…") { isChoosingFolder = true }
                Button("Export All Chats") { export() }
                    .disabled(folderName == nil)
                Toggle("Export each chat after a reply", isOn: $autoExport)
                    .disabled(folderName == nil)
                if let exportStatus {
                    Text(verbatim: exportStatus)
                        .font(.callout)
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                }
            } header: {
                Text("Markdown Export")
            } footer: {
                Text("Chats are written to a \"Local MLX\" subfolder, for example in an Obsidian vault. Exporting again replaces those files.")
            }
        }
        .task {
            folderName = MarkdownFolderExport.folder()?.lastPathComponent
            await reload()
        }
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { result in
            do {
                let url = try result.get()
                try MarkdownFolderExport.remember(url)
                folderName = url.lastPathComponent
                exportStatus = nil
            } catch {
                exportStatus = error.localizedDescription
            }
        }
        .confirmationDialog(
            "Forget this fact?",
            isPresented: Binding(get: { entryToForget != nil }, set: { if !$0 { entryToForget = nil } }),
            titleVisibility: .visible,
            presenting: entryToForget
        ) { entry in
            Button("Forget", role: .destructive) { forget(entry) }
        } message: { entry in
            Text(verbatim: entry.text)
        }
        .alert(
            "Edit Memory",
            isPresented: Binding(get: { editedEntry != nil }, set: { if !$0 { editedEntry = nil } }),
            presenting: editedEntry
        ) { entry in
            TextField("Memory", text: $editedText)
            Button("Save") {
                let text = editedText
                change { try await store.update(id: entry.id, text: text) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Forget everything?", isPresented: $confirmsDeletingAll) {
            Button("Forget Everything", role: .destructive) {
                let defaults = UserDefaults.standard
                let memorySynced = defaults.bool(forKey: ICloudSyncPreferenceKeys.enabled)
                    && defaults.bool(forKey: ICloudSyncPreferenceKeys.memory)
                change { try await store.deleteAll(memorySynced: memorySynced) }
            }
        } message: {
            Text("Facts kept by projects are removed too.")
        }
    }

    private var visibleEntries: [MemoryEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return entries
            .filter { entry in
                (selectedCategory == nil || entry.category == selectedCategory)
                    && (query.isEmpty || entry.text.localizedStandardContains(query))
            }
            .sorted { $0.pinned && !$1.pinned }
    }

    private var categoryBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                LocalMLXFilterChip(title: "All", isSelected: selectedCategory == nil) {
                    selectedCategory = nil
                }
                ForEach(MemoryCategory.allCases) { category in
                    LocalMLXFilterChip(verbatim: category.title, isSelected: selectedCategory == category) {
                        selectedCategory = category
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    private func row(for entry: MemoryEntry) -> some View {
        HStack(spacing: LocalMLXTheme.Spacing.md) {
            Image(systemName: entry.category.symbolName)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .frame(width: LocalMLXTheme.Spacing.xl)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: entry.text)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 4) {
                    Text(verbatim: entry.category.title)
                    Text(verbatim: "·")
                    Text(entry.updatedAt, format: .dateTime.day().month(.abbreviated).year())
                }
                .font(.caption)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
            }
            Spacer(minLength: 4)
            Button(entry.pinned ? "Unpin" : "Pin", systemImage: entry.pinned ? "pin.fill" : "pin") {
                togglePin(entry)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .foregroundStyle(entry.pinned ? AnyShapeStyle(LocalMLXTheme.accent) : AnyShapeStyle(LocalMLXTheme.Ink.secondary))
            .localMLXTouchTarget()
            Menu {
                actions(for: entry)
            } label: {
                Label("Actions", systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
                    .localMLXTouchTarget()
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .contextMenu { actions(for: entry) }
    }

    @ViewBuilder
    private func actions(for entry: MemoryEntry) -> some View {
        Button("Edit…", systemImage: "pencil") {
            editedText = entry.text
            editedEntry = entry
        }
        Button(entry.pinned ? "Unpin" : "Pin", systemImage: "pin") { togglePin(entry) }
        Menu("Category", systemImage: "tag") {
            ForEach(MemoryCategory.allCases) { category in
                Button(category.title, systemImage: category.symbolName) {
                    change { try await store.update(id: entry.id, category: category) }
                }
            }
        }
        Divider()
        Button("Forget", systemImage: "trash", role: .destructive) { entryToForget = entry }
    }

    private func togglePin(_ entry: MemoryEntry) {
        change { try await store.update(id: entry.id, isPinned: !entry.pinned) }
    }

    private func reload() async {
        do {
            entries = try await store.entries()
        } catch {
            failure = error.localizedDescription
        }
    }

    private func add() {
        let text = draft
        draft = ""
        change { try await store.add(text) }
    }

    private func forget(_ entry: MemoryEntry) {
        change { try await store.delete(id: entry.id) }
    }

    private func change(_ operation: @escaping () async throws -> Void) {
        Task {
            failure = nil
            do {
                try await operation()
            } catch {
                StoreDiagnostics.recordFailure(error, during: "Updating memory")
                failure = error.localizedDescription
            }
            await reload()
            await coordinator?.chatViewModel.refreshMemories()
            await coordinator?.sync.syncIfEnabled()
        }
    }

    private func export() {
        Task {
            do {
                guard let coordinator else { return }
                let count = try await coordinator.exportChatsAsMarkdown()
                exportStatus = localizedString("\(count) chats exported")
            } catch {
                exportStatus = error.localizedDescription
            }
        }
    }
}
