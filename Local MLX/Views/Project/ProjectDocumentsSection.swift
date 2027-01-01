import SwiftUI
import UniformTypeIdentifiers

/// The documents of a project: which workspace its chats read, and files added to it in place.
struct ProjectDocumentsSection: View {
    let store: LocalDocumentWorkspaceStore
    let projectName: String
    @Binding var workspaceID: UUID?

    /// Nil while the workspaces are being read.
    @State private var workspaces: [DocumentWorkspace]?
    @State private var isImporterPresented = false
    @State private var isReading = false
    @State private var failure: String?

    private static let listedDocuments = 5

    private var selected: DocumentWorkspace? {
        workspaces?.first { $0.id == workspaceID }
    }

    var body: some View {
        Section {
            picker
                .task { await reload() }
            if let selected {
                ForEach(selected.documents.prefix(Self.listedDocuments)) { document in
                    Label(document.fileName, systemImage: document.format.symbolName)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if selected.documents.count > Self.listedDocuments {
                    Text("\(selected.documents.count - Self.listedDocuments) more")
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                }
            }
            addButton
            if let failure {
                Label(failure, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(LocalMLXTheme.warningTint)
            }
        } header: {
            Text("Documents")
        } footer: {
            Text("Searched while a chat of this project is open. Added files are saved right away.")
        }
    }

    private var picker: some View {
        Picker("Document Workspace", selection: $workspaceID) {
            Text("Off").tag(Optional<UUID>.none)
            ForEach(workspaces ?? []) { workspace in
                Text(workspace.name).tag(Optional(workspace.id))
            }
            if let missing = workspaceID, selected == nil {
                Text(workspaces == nil ? "Loading…" : "Unavailable workspace").tag(Optional(missing))
            }
        }
    }

    private var addButton: some View {
        Button {
            isImporterPresented = true
        } label: {
            if isReading {
                ProgressView("Reading…")
            } else {
                Label("Add Files…", systemImage: "plus")
            }
        }
        // A new workspace takes the project's name, so it needs one.
        .disabled(isReading || workspaces == nil || (selected == nil && projectName.isEmpty))
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [.pdf, .plainText, .markdown, .commaSeparatedText, .image],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                Task { await add(urls) }
            case .failure(let error):
                failure = error.localizedDescription
            }
        }
    }

    private func reload() async {
        do {
            workspaces = try await store.workspaces()
        } catch {
            workspaces = []
            failure = error.localizedDescription
        }
    }

    private func add(_ urls: [URL]) async {
        guard !urls.isEmpty else { return }
        isReading = true
        failure = nil
        defer { isReading = false }
        var created: UUID?
        do {
            var target = selected?.id
            if target == nil {
                let workspace = try await store.createWorkspace(named: String(projectName.prefix(80)))
                created = workspace.id
                target = workspace.id
            }
            guard let target else { return }
            _ = try await store.addDocuments(from: urls, to: target)
            workspaceID = target
        } catch {
            failure = error.localizedDescription
            // A workspace made for files that could not be read holds nothing.
            if let created {
                do {
                    try await store.removeWorkspace(id: created)
                } catch {
                    StoreDiagnostics.recordFailure(error, during: "Removing an empty workspace")
                }
            }
        }
        await reload()
    }
}
