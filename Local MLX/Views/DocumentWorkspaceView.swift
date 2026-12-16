import SwiftUI
import UniformTypeIdentifiers

/// Local document collections with bounded lexical retrieval and source labels.
@MainActor
struct DocumentWorkspaceView: View {
    private let store: LocalDocumentWorkspaceStore
    private let onUseInChat: (([DocumentAttachment], String) -> Void)?

    @State private var workspaces = [DocumentWorkspace]()
    @State private var selectedWorkspaceID: UUID?
    @State private var searchText = ""
    @State private var searchResults = [DocumentWorkspaceSearchHit]()
    @State private var activeSearchRequestID = UUID()
    @State private var importWorkspaceID: UUID?
    @State private var isFileImporterPresented = false
    @State private var isCreateSheetPresented = false
    @State private var workspaceToRemove: DocumentWorkspace?
    @State private var documentToRemove: DocumentWorkspaceDocument?
    @State private var isWorkspaceRemovalPresented = false
    @State private var isDocumentRemovalPresented = false
    @State private var isWorking = false
    @State private var isLoading = true
    @State private var isSearching = false
    @State private var errorMessage: String?

    init(
        store: LocalDocumentWorkspaceStore = .shared,
        onUseInChat: (([DocumentAttachment], String) -> Void)? = nil
    ) {
        self.store = store
        self.onUseInChat = onUseInChat
    }

    private var selectedWorkspace: DocumentWorkspace? {
        guard let selectedWorkspaceID else { return nil }
        return workspaces.first { $0.id == selectedWorkspaceID }
    }

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        Group {
            if isLoading {
                ProgressView("Loading Workspaces")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if horizontalSizeClass == .compact {
                if let workspace = selectedWorkspace {
                    workspaceDetail(workspace)
                } else if workspaces.isEmpty {
                    emptyWorkspacesState
                } else {
                    workspaceSidebar
                }
            } else {
                HStack(spacing: 0) {
                    workspaceSidebar
                        .frame(width: 240)
                        .background(LocalMLXTheme.cardBackground)

                    Divider()

                    workspaceDetailPane
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .background(LocalMLXTheme.canvasBackground)
        .navigationTitle(selectedWorkspace?.name ?? "Document Workspaces")
        .toolbar {
            if horizontalSizeClass == .compact, selectedWorkspace != nil {
                ToolbarItem(placement: .navigation) {
                    Button {
                        selectedWorkspaceID = nil
                    } label: {
                        Label("Document Workspaces", systemImage: "chevron.left")
                    }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isCreateSheetPresented = true
                } label: {
                    Label("Create Workspace", systemImage: "plus")
                }
                .help("Create a local collection for related documents")
            }
            if selectedWorkspace != nil {
                ToolbarItem(placement: .automatic) {
                    Button(role: .destructive) {
                        workspaceToRemove = selectedWorkspace
                        isWorkspaceRemovalPresented = true
                    } label: {
                        Label("Remove Workspace", systemImage: "trash")
                    }
                    .help("Remove this workspace and its extracted text")
                }
            }
        }
        .task {
            await reloadWorkspaces()
        }
        .onChange(of: selectedWorkspaceID) { _, _ in
            invalidateSearchRequest()
            searchText = ""
            searchResults = []
        }
        .onChange(of: searchText) { _, _ in
            searchResults = []
        }
        .fileImporter(
            isPresented: $isFileImporterPresented,
            allowedContentTypes: Self.supportedFileTypes,
            allowsMultipleSelection: true,
            onCompletion: handleFileImport
        )
        .sheet(isPresented: $isCreateSheetPresented) {
            CreateDocumentWorkspaceSheet { name in
                Task { await createWorkspace(named: name) }
            }
        }
        .confirmationDialog(
            "Remove this workspace?",
            isPresented: $isWorkspaceRemovalPresented,
            presenting: workspaceToRemove
        ) { workspace in
            Button("Remove Workspace", role: .destructive) {
                Task { await removeWorkspace(workspace) }
            }
            Button("Cancel", role: .cancel) { workspaceToRemove = nil }
        } message: { workspace in
            Text("This removes \(workspace.name) and its saved text extracts. Original files are not changed.")
        }
        .confirmationDialog(
            "Remove this document?",
            isPresented: $isDocumentRemovalPresented,
            presenting: documentToRemove
        ) { document in
            Button("Remove Document", role: .destructive) {
                guard let workspaceID = selectedWorkspaceID else { return }
                Task { await removeDocument(document, from: workspaceID) }
            }
            Button("Cancel", role: .cancel) { documentToRemove = nil }
        } message: { document in
            Text("This removes the extracted text for \(document.fileName) from this workspace. The original file is not changed.")
        }
        .alert("Document Workspaces", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            if let errorMessage {
                Text(errorMessage)
            } else {
                Text("An unexpected error occurred.")
            }
        }
    }

    @ViewBuilder
    private var workspaceDetailPane: some View {
        if let workspace = selectedWorkspace {
            workspaceDetail(workspace)
        } else if workspaces.isEmpty {
            emptyWorkspacesState
        } else {
            ContentUnavailableView(
                "Choose a Workspace",
                systemImage: "folder",
                description: Text("Select a workspace from the list to view or search its documents.")
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var emptyWorkspacesState: some View {
        ContentUnavailableView {
            Label("No Workspaces Yet", systemImage: "folder.badge.plus")
        } description: {
            Text("Create a local workspace to organize documents and search their contents.")
        } actions: {
            Button("Create Workspace") {
                isCreateSheetPresented = true
            }
            .buttonStyle(.borderedProminent)
            .tint(LocalMLXTheme.accent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var workspaceSidebar: some View {
        List(selection: $selectedWorkspaceID) {
            ForEach(workspaces) { workspace in
                VStack(alignment: .leading, spacing: 5) {
                    Text(workspace.name)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Image(systemName: "doc.text")
                        Text("\(workspace.documents.count) documents")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .tag(workspace.id)
                .padding(.vertical, 4)
                .contextMenu {
                    Button("Remove Workspace", role: .destructive) {
                        workspaceToRemove = workspace
                        isWorkspaceRemovalPresented = true
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .overlay(alignment: .bottom) {
            if isWorking {
                ProgressView("Updating Workspace…")
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(.regularMaterial)
            }
        }
    }

    private func workspaceDetail(_ workspace: DocumentWorkspace) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(workspace.name)
                        .font(.largeTitle.weight(.bold))
                        .lineLimit(2)

                    HStack(spacing: 10) {
                        Label("\(workspace.documents.count) documents", systemImage: "doc.text")
                        LocalMLXStatusPill(title: "On Device", symbol: "lock.shield")
                    }
                    .font(.subheadline)

                    Text("Files and extracted text are stored on this device. Original files are not copied into the workspace.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                searchPanel(for: workspace)
                documentsPanel(for: workspace)
                searchResultsPanel(for: workspace)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: LocalMLXTheme.contentWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .background(LocalMLXTheme.canvasBackground)
    }

    private func searchPanel(for workspace: DocumentWorkspace) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                TextField("Search this workspace", text: $searchText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await searchWorkspace(workspace.id) } }
                    .disabled(isWorking || isSearching)
                Button("Search") {
                    Task { await searchWorkspace(workspace.id) }
                }
                .buttonStyle(.bordered)
                .disabled(searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isWorking || isSearching)
            }
            if isSearching {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text("Keyword search runs locally. Results are ranked by matching words.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.outline.frame(height: 1)
        }
    }

    private func documentsPanel(for workspace: DocumentWorkspace) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Documents")
                        .font(.title2.weight(.semibold))
                    Text("Add PDF, text, Markdown, CSV, or image files. Local OCR is used for images.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 10)
                Button {
                    importWorkspaceID = workspace.id
                    isFileImporterPresented = true
                } label: {
                    Label("Add Files", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .tint(LocalMLXTheme.accent)
                .disabled(isWorking)
            }

            if workspace.documents.isEmpty {
                ContentUnavailableView(
                    "No Documents Yet",
                    systemImage: "doc.badge.plus",
                    description: Text("Add supported files above to index their contents locally.")
                )
                .frame(minHeight: 150)
            } else {
                VStack(spacing: 0) {
                    ForEach(workspace.documents) { document in
                        documentRow(document)
                    }
                }
            }
        }
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.outline.frame(height: 1)
        }
    }

    @ViewBuilder
    private func searchResultsPanel(for workspace: DocumentWorkspace) -> some View {
        if !searchResults.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Matching Passages")
                        .font(.title2.weight(.semibold))
                    Spacer(minLength: 8)
                    if let onUseInChat {
                        Button("Use Sources in Chat") {
                            Task { await useSearchResults(in: workspace.id, callback: onUseInChat) }
                        }
                        .buttonStyle(.bordered)
                        .disabled(isWorking || isSearching)
                    }
                }
                ForEach(searchResults) { hit in
                    searchHitCard(hit)
                }
            }
            .padding(.vertical, 18)
            .overlay(alignment: .bottom) {
                LocalMLXTheme.outline.frame(height: 1)
            }
        } else if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isWorking && !isSearching {
            ContentUnavailableView(
                "No Matching Passages",
                systemImage: "magnifyingglass",
                description: Text("Try different words from the documents.")
            )
            .frame(minHeight: 140)
            .frame(maxWidth: .infinity)
        }
    }

    private func documentRow(_ document: DocumentWorkspaceDocument) -> some View {
        HStack(spacing: 12) {
            Image(systemName: document.format.symbolName)
                .foregroundStyle(LocalMLXTheme.accent)
                .frame(width: 38, height: 38)
                .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(document.fileName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: 8) {
                    Text(document.format.rawValue.uppercased())
                    Text("Added \(document.addedAt, format: .dateTime.month().day().year())")
                    if document.isTruncated {
                        Label("Text extraction reached its local limit", systemImage: "exclamationmark.triangle.fill")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button(role: .destructive) {
                documentToRemove = document
                isDocumentRemovalPresented = true
            } label: {
                Image(systemName: "trash")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("Remove extracted text from this workspace")
            .accessibilityLabel("Remove \(document.fileName)")
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    private func searchHitCard(_ hit: DocumentWorkspaceSearchHit) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(hit.sourceLabel, systemImage: "text.quote")
                .font(.subheadline.weight(.medium))
            Text(hit.segment.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            if hit.isTruncated {
                Text("This document was truncated at the local extraction limit.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.outline.frame(height: 1)
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        guard let workspaceID = importWorkspaceID else { return }
        switch result {
        case .success(let urls):
            Task { await importFiles(urls, into: workspaceID) }
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }

    private func reloadWorkspaces(preferredID: UUID? = nil) async {
        if workspaces.isEmpty { isLoading = true }
        defer { isLoading = false }
        do {
            let loaded = try await store.workspaces()
            workspaces = loaded
            if let preferredID, loaded.contains(where: { $0.id == preferredID }) {
                selectedWorkspaceID = preferredID
            } else if let selectedWorkspaceID, loaded.contains(where: { $0.id == selectedWorkspaceID }) {
                self.selectedWorkspaceID = selectedWorkspaceID
            } else {
                selectedWorkspaceID = loaded.first?.id
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func createWorkspace(named name: String) async {
        do {
            let workspace = try await store.createWorkspace(named: name)
            searchText = ""
            searchResults = []
            await reloadWorkspaces(preferredID: workspace.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func importFiles(_ urls: [URL], into workspaceID: UUID) async {
        isWorking = true
        defer { isWorking = false }
        do {
            let updated = try await store.addDocuments(from: urls, to: workspaceID)
            searchResults = []
            await reloadWorkspaces(preferredID: updated.id)
        } catch is CancellationError {
            // A cancelled import publishes no workspace change.
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func searchWorkspace(_ workspaceID: UUID) async {
        guard !isSearching else { return }
        let requestID = UUID()
        activeSearchRequestID = requestID
        let query = searchText
        isSearching = true
        defer {
            if activeSearchRequestID == requestID {
                isSearching = false
            }
        }
        do {
            let results = try await store.search(in: workspaceID, query: query)
            guard activeSearchRequestID == requestID,
                  selectedWorkspaceID == workspaceID,
                  searchText == query
            else { return }
            searchResults = results
        } catch {
            guard activeSearchRequestID == requestID,
                  selectedWorkspaceID == workspaceID
            else { return }
            errorMessage = error.localizedDescription
        }
    }

    private func useSearchResults(
        in workspaceID: UUID,
        callback: ([DocumentAttachment], String) -> Void
    ) async {
        guard !isSearching else { return }
        let requestID = UUID()
        activeSearchRequestID = requestID
        let query = searchText
        isSearching = true
        defer {
            if activeSearchRequestID == requestID {
                isSearching = false
            }
        }
        do {
            let attachments = try await store.retrievedAttachments(
                in: workspaceID,
                query: query
            )
            guard activeSearchRequestID == requestID,
                  selectedWorkspaceID == workspaceID,
                  searchText == query,
                  !attachments.isEmpty
            else { return }
            callback(attachments, query)
        } catch {
            guard activeSearchRequestID == requestID,
                  selectedWorkspaceID == workspaceID
            else { return }
            errorMessage = error.localizedDescription
        }
    }

    private func invalidateSearchRequest() {
        activeSearchRequestID = UUID()
        isSearching = false
    }

    private func removeDocument(_ document: DocumentWorkspaceDocument, from workspaceID: UUID) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            let updated = try await store.removeDocument(id: document.id, from: workspaceID)
            documentToRemove = nil
            searchResults = []
            await reloadWorkspaces(preferredID: updated.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func removeWorkspace(_ workspace: DocumentWorkspace) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await store.removeWorkspace(id: workspace.id)
            workspaceToRemove = nil
            searchText = ""
            searchResults = []
            await reloadWorkspaces()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private static let supportedFileTypes: [UTType] = [
        .pdf,
        .plainText,
        .commaSeparatedText,
        .image,
        UTType(filenameExtension: "md") ?? .plainText,
        UTType(filenameExtension: "markdown") ?? .plainText
    ]
}

@MainActor
private struct CreateDocumentWorkspaceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    let onCreate: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "folder.badge.plus")
                    .font(.title2)
                    .foregroundStyle(LocalMLXTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Create Workspace")
                        .font(.title2.weight(.semibold))
                    Text("Group related documents in a searchable local collection.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            TextField("Workspace name", text: $name)
                .textFieldStyle(.roundedBorder)
                .controlSize(.large)
                .onSubmit(create)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button("Create") { create() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(LocalMLXTheme.accent)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(28)
        #if os(macOS)
        .frame(minWidth: 440)
        #endif
    }

    private func create() {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        onCreate(value)
        dismiss()
    }
}
