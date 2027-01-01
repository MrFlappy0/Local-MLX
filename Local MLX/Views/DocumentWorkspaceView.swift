import SwiftUI
import UniformTypeIdentifiers

/// Local document collections with bounded retrieval and source labels.
@MainActor
struct DocumentWorkspaceView: View {
    private let store: LocalDocumentWorkspaceStore
    private let isPresentedAsSheet: Bool
    private let onUseInChat: (([DocumentAttachment], String) -> Void)?

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    @State private var workspaces = [DocumentWorkspace]()
    @State private var selectedWorkspaceID: UUID?
    @State private var searchText = ""
    @State private var searchResults = [DocumentWorkspaceSearchHit]()
    @State private var hasSearchedCurrentQuery = false
    @State private var activeSearchRequestID = UUID()
    @State private var importWorkspaceID: UUID?
    @State private var isFileImporterPresented = false
    @State private var isCreateSheetPresented = false
    @State private var workspaceToRename: DocumentWorkspace?
    @State private var workspaceToRemove: DocumentWorkspace?
    @State private var documentToRemove: DocumentWorkspaceDocument?
    @State private var isWorkspaceRemovalPresented = false
    @State private var isDocumentRemovalPresented = false
    @State private var isWorking = false
    @State private var isLoading = true
    @State private var isSearching = false
    @State private var noticeTone: LocalMLXNoticeTone = .warning
    @State private var noticeMessage: String?
    @State private var indexStatus = [UUID: DocumentIndexStatus]()
    @State private var reading: (workspaceID: UUID, names: [String])?
    @State private var isDropTargeted = false

    init(
        store: LocalDocumentWorkspaceStore = .shared,
        isPresentedAsSheet: Bool = false,
        onUseInChat: (([DocumentAttachment], String) -> Void)? = nil
    ) {
        self.store = store
        self.isPresentedAsSheet = isPresentedAsSheet
        self.onUseInChat = onUseInChat
    }

    private var selectedWorkspace: DocumentWorkspace? {
        guard let selectedWorkspaceID else { return nil }
        return workspaces.first { $0.id == selectedWorkspaceID }
    }

    var body: some View {
        Group {
            if isPresentedAsSheet {
                NavigationStack {
                    mainContent
                }
            } else {
                mainContent
            }
        }
    }

    private var mainContent: some View {
        Group {
            if isLoading {
                ProgressView("Loading Workspaces")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                #if os(macOS)
                HSplitView {
                    workspaceSidebar
                        .frame(minWidth: 210, idealWidth: 250, maxWidth: 320)

                    workspaceDetailPane
                        .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
                }
                #else
                if horizontalSizeClass == .compact {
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
                            .frame(minWidth: 220, idealWidth: 250, maxWidth: 300)

                        Divider()

                        workspaceDetailPane
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                #endif
            }
        }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: LocalMLXTheme.mediumCornerRadius, style: .continuous)
                    .strokeBorder(LocalMLXTheme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .padding(LocalMLXTheme.Spacing.sm)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: DroppedFiles.acceptedTypes, isTargeted: $isDropTargeted, perform: handleDrop)
        .overlay(alignment: .bottom) {
            // Files being read have a row of their own.
            if isWorking, reading == nil {
                ProgressView("Updating Workspace…")
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(.regularMaterial)
            }
        }
        .background(LocalMLXTheme.canvasBackground)
        .navigationTitle(selectedWorkspace?.name ?? localizedString("Document Workspaces", locale: locale))
        .toolbar {
            if isPresentedAsSheet {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            if horizontalSizeClass == .compact, selectedWorkspace != nil {
                ToolbarItem(placement: .navigation) {
                    Button {
                        selectedWorkspaceID = nil
                    } label: {
                        Label("Document Workspaces", systemImage: "chevron.backward")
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
            if let selectedWorkspace {
                ToolbarItem(placement: .automatic) {
                    Menu {
                        Button("Rename Workspace…", systemImage: "pencil") {
                            workspaceToRename = selectedWorkspace
                        }
                        Divider()
                        Button("Remove Workspace", systemImage: "trash", role: .destructive) {
                            workspaceToRemove = selectedWorkspace
                            isWorkspaceRemovalPresented = true
                        }
                    } label: {
                        Label("Workspace Actions", systemImage: "ellipsis.circle")
                    }
                }
            }
        }
        .task {
            await reloadWorkspaces()
        }
        .task(id: selectedWorkspace?.documents.map(\.id)) {
            await followIndexing()
        }
        .onChange(of: selectedWorkspaceID) { _, _ in
            invalidateSearchRequest()
            searchText = ""
            searchResults = []
            hasSearchedCurrentQuery = false
        }
        .onChange(of: searchText) { _, _ in
            searchResults = []
            hasSearchedCurrentQuery = false
        }
        .fileImporter(
            isPresented: $isFileImporterPresented,
            allowedContentTypes: Self.supportedFileTypes,
            allowsMultipleSelection: true,
            onCompletion: handleFileImport
        )
        .sheet(isPresented: $isCreateSheetPresented) {
            WorkspaceNameSheet(
                title: "Create Workspace",
                subtitle: "Group related documents in a searchable local collection.",
                confirmTitle: "Create",
                initialName: "",
                symbol: "folder.badge.plus"
            ) { name in
                Task { await createWorkspace(named: name) }
            }
        }
        .sheet(item: $workspaceToRename) { workspace in
            WorkspaceNameSheet(
                title: "Rename Workspace",
                subtitle: "Rename this local document collection without modifying your original files.",
                confirmTitle: "Save",
                initialName: workspace.name,
                symbol: "pencil"
            ) { updatedName in
                Task { await renameWorkspace(workspace, to: updatedName) }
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
    }

    @ViewBuilder
    private var workspaceDetailPane: some View {
        if let workspace = selectedWorkspace {
            workspaceDetail(workspace)
        } else if workspaces.isEmpty {
            emptyWorkspacesState
        } else {
            LocalMLXEmptyState(
                title: "Choose a Workspace",
                message: "Select a workspace from the list to view or search its documents."
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var emptyWorkspacesState: some View {
        VStack(spacing: LocalMLXTheme.Spacing.md) {
            if let noticeMessage {
                LocalMLXInlineNotice(
                    tone: noticeTone,
                    message: noticeMessage,
                    onDismiss: { self.noticeMessage = nil }
                )
                .frame(maxWidth: 520)
            }

            LocalMLXEmptyState(
                title: "No Workspaces Yet",
                message: "Create a local workspace to index PDFs, notes, CSV files, and images locally on your device."
            ) {
                Button("Create Workspace") {
                    isCreateSheetPresented = true
                }
                .localMLXProminentButton()
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var workspaceSidebar: some View {
        DocumentWorkspaceList(
            workspaces: workspaces,
            selectedWorkspaceID: $selectedWorkspaceID,
            onRename: { workspaceToRename = $0 },
            onRemove: {
                workspaceToRemove = $0
                isWorkspaceRemovalPresented = true
            }
        )
    }

    private func workspaceDetail(_ workspace: DocumentWorkspace) -> some View {
        DocumentWorkspaceDetail(
            workspace: workspace,
            searchText: $searchText,
            searchResults: searchResults,
            hasSearchedCurrentQuery: hasSearchedCurrentQuery,
            isWorking: isWorking,
            isSearching: isSearching,
            noticeTone: noticeTone,
            noticeMessage: noticeMessage,
            indexStatus: indexStatus,
            readingFileNames: reading?.workspaceID == workspace.id ? reading?.names ?? [] : [],
            // A sheet opened from a chat fills its composer; the screen sends the question.
            askTitle: isPresentedAsSheet ? "Use in Chat" : "Ask",
            onDismissNotice: { noticeMessage = nil },
            onRename: { workspaceToRename = workspace },
            onAddFiles: {
                importWorkspaceID = workspace.id
                isFileImporterPresented = true
            },
            onSearch: { Task { await searchWorkspace(workspace.id) } },
            onAsk: onUseInChat.map { callback in
                { Task { await useSearchResults(in: workspace.id, callback: callback) } }
            },
            onRemoveDocument: {
                documentToRemove = $0
                isDocumentRemovalPresented = true
            }
        )
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        guard let workspaceID = importWorkspaceID else { return }
        switch result {
        case .success(let urls):
            Task { await importFiles(urls, into: workspaceID) }
        case .failure(let error):
            let nsError = error as NSError
            guard !(nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError) else {
                return
            }
            presentError(error.localizedDescription)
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
            presentError(error.localizedDescription)
        }
    }

    private func createWorkspace(named name: String) async {
        do {
            let workspace = try await store.createWorkspace(named: name)
            searchText = ""
            searchResults = []
            hasSearchedCurrentQuery = false
            await reloadWorkspaces(preferredID: workspace.id)
        } catch {
            presentError(error.localizedDescription)
        }
    }

    private func renameWorkspace(_ workspace: DocumentWorkspace, to name: String) async {
        do {
            let renamed = try await store.renameWorkspace(id: workspace.id, to: name)
            searchResults = []
            hasSearchedCurrentQuery = false
            await reloadWorkspaces(preferredID: renamed.id)
            noticeTone = .success
            noticeMessage = localizedString("Workspace renamed to \"\(renamed.name)\".", locale: locale)
        } catch {
            presentError(error.localizedDescription)
        }
    }

    private func importFiles(_ urls: [URL], into workspaceID: UUID) async {
        isWorking = true
        reading = (workspaceID, urls.map(\.lastPathComponent))
        defer {
            isWorking = false
            reading = nil
        }
        do {
            let updated = try await store.addDocuments(from: urls, to: workspaceID)
            searchResults = []
            hasSearchedCurrentQuery = false
            await reloadWorkspaces(preferredID: updated.id)
        } catch is CancellationError {
            // A cancelled import publishes no workspace change.
        } catch {
            presentError(error.localizedDescription)
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        // Without a workspace the first drop creates one; a list of them needs a choice first.
        guard !isWorking, !isLoading, !providers.isEmpty,
              selectedWorkspaceID != nil || workspaces.isEmpty
        else { return false }
        // Both are set now: the selection can change, or a second drop arrive, while the items are read.
        let target = selectedWorkspaceID
        isWorking = true
        Task { await importDropped(providers, into: target) }
        return true
    }

    private func importDropped(_ providers: [NSItemProvider], into target: UUID?) async {
        defer { isWorking = false }
        let loaded: DroppedFiles.Loaded
        do {
            loaded = try await DroppedFiles.load(providers)
        } catch {
            presentError(localizedString("The dropped item could not be read.", locale: locale))
            return
        }
        defer { loaded.removeCopies() }
        if target == nil {
            await createWorkspace(named: localizedString("Documents", locale: locale))
        }
        guard let workspaceID = target ?? selectedWorkspaceID else { return }
        await importFiles(loaded.urls, into: workspaceID)
    }

    /// Reads the state of each document until none is waiting.
    private func followIndexing() async {
        guard let workspaceID = selectedWorkspaceID else { return }
        while !Task.isCancelled {
            // A workspace that cannot be read is reported when it is loaded or searched.
            guard let statuses = try? await store.indexStatus(of: workspaceID), !Task.isCancelled else { return }
            indexStatus = statuses
            guard statuses.values.contains(where: \.isIndexing) else { return }
            try? await Task.sleep(for: .milliseconds(500))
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
            hasSearchedCurrentQuery = true
        } catch {
            guard activeSearchRequestID == requestID,
                  selectedWorkspaceID == workspaceID
            else { return }
            presentError(error.localizedDescription)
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
                  searchText == query
            else { return }
            guard !attachments.isEmpty else {
                noticeTone = .info
                noticeMessage = localizedString("No passage in these documents matches your question. Try other words.", locale: locale)
                return
            }
            // A message carries up to four documents; the best matches come first.
            callback(Array(attachments.prefix(4)), query)
        } catch {
            guard activeSearchRequestID == requestID,
                  selectedWorkspaceID == workspaceID
            else { return }
            presentError(error.localizedDescription)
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
            hasSearchedCurrentQuery = false
            await reloadWorkspaces(preferredID: updated.id)
        } catch {
            presentError(error.localizedDescription)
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
            hasSearchedCurrentQuery = false
            await reloadWorkspaces()
        } catch {
            presentError(error.localizedDescription)
        }
    }

    private func presentError(_ message: String) {
        noticeTone = .warning
        noticeMessage = message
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
