import SwiftUI
import UniformTypeIdentifiers

struct MemorySettingsPage: View {
    let coordinator: AppCoordinator?

    @AppStorage(MemoryPreferenceKeys.enabled) private var isEnabled = true
    @AppStorage(MemoryPreferenceKeys.autoCapture) private var autoCapture = true
    @AppStorage(MarkdownFolderExport.autoKey) private var autoExport = false

    @State private var entries: [MemoryEntry] = []
    @State private var draft = ""
    @State private var confirmsDeletingAll = false
    @State private var entryToForget: MemoryEntry?
    @State private var failure: String?
    @State private var isChoosingFolder = false
    @State private var folderName: String?
    @State private var exportStatus: String?

    private var store: LocalMemoryStore { .shared }

    var body: some View {
        Form {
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
                if entries.isEmpty {
                    Text("Nothing remembered yet.")
                        .foregroundStyle(.secondary)
                }
                ForEach(entries) { entry in
                    LabeledContent {
                        Button("Forget", systemImage: "trash", role: .destructive) { entryToForget = entry }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                    } label: {
                        Text(verbatim: entry.text)
                        Text(entry.updatedAt, format: .dateTime.day().month(.abbreviated).year())
                    }
                }
                if !entries.isEmpty {
                    Button("Forget Everything", role: .destructive) { confirmsDeletingAll = true }
                }
            } header: {
                Text("Remembered")
            } footer: {
                if let failure {
                    Label(failure, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(LocalMLXTheme.warningTint)
                }
            }

            Section {
                LabeledContent("Folder") {
                    Text(verbatim: folderName ?? "—")
                        .foregroundStyle(.secondary)
                }
                Button("Choose Folder…") { isChoosingFolder = true }
                Button("Export All Chats") { export() }
                    .disabled(folderName == nil)
                Toggle("Export each chat after a reply", isOn: $autoExport)
                    .disabled(folderName == nil)
                if let exportStatus {
                    Text(verbatim: exportStatus)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Markdown Export")
            } footer: {
                Text("Chats are written to a \"Local MLX\" subfolder, for example in an Obsidian vault. Exporting again replaces those files.")
            }
        }
        .formStyle(.grouped)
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
        .confirmationDialog("Forget everything?", isPresented: $confirmsDeletingAll) {
            Button("Forget Everything", role: .destructive) {
                change { try await store.deleteAll() }
            }
        }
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
