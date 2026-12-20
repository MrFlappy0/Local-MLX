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
        .overlay(alignment: .bottom) {
            if isWorking {
                ProgressView("Updating Workspace…")
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(.regularMaterial)
            }
        }
        .background(LocalMLXTheme.canvasBackground)
        .navigationTitle(selectedWorkspace?.name ?? "Document Workspaces")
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
            ContentUnavailableView(
                "Choose a Workspace",
                systemImage: "folder",
                description: Text("Select a workspace from the list to view or search its documents.")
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

            ContentUnavailableView {
                Label("No Workspaces Yet", systemImage: "folder.badge.plus")
            } description: {
                Text("Create a local workspace to index PDFs, notes, CSV files, and images locally on your device.")
            } actions: {
                Button("Create Workspace") {
                    isCreateSheetPresented = true
                }
                .buttonStyle(.borderedProminent)
                .tint(LocalMLXTheme.accent)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var workspaceSidebar: some View {
        List {
            ForEach(workspaces) { workspace in
                let isSelected = selectedWorkspaceID == workspace.id
                Button {
                    selectedWorkspaceID = workspace.id
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(workspace.name)
                                .font(.body.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            HStack(spacing: 5) {
                                Image(systemName: "doc.text")
                                Text("\(workspace.documents.count) documents")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .listRowBackground(
                    RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.small, style: .continuous)
                        .fill(isSelected ? LocalMLXTheme.accentWash : Color.clear)
                )
                .contextMenu {
                    Button("Rename Workspace…", systemImage: "pencil") {
                        workspaceToRename = workspace
                    }
                    Divider()
                    Button("Remove Workspace", systemImage: "trash", role: .destructive) {
                        workspaceToRemove = workspace
                        isWorkspaceRemovalPresented = true
                    }
                }
            }
        }
        .listStyle(.sidebar)
    }

    private func workspaceDetail(_ workspace: DocumentWorkspace) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.lg) {
                LocalMLXPageHeader(
                    verbatim: workspace.name,
                    subtitle: "Extracted text and search indexes stay strictly on this device. Original user files remain untouched.",
                    statusTitle: "On Device",
                    statusSymbol: "lock.shield",
                    statusTint: LocalMLXTheme.successTint
                ) {
                    LocalMLXFlowLayout(spacing: 8, lineSpacing: 6) {
                        LocalMLXMetricBadge(
                            text: localizedString("\(workspace.documents.count) documents", locale: locale),
                            symbol: "doc.text"
                        )
                        Button {
                            workspaceToRename = workspace
                        } label: {
                            Label("Rename", systemImage: "pencil")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button {
                            importWorkspaceID = workspace.id
                            isFileImporterPresented = true
                        } label: {
                            Label("Add Files", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LocalMLXTheme.accent)
                        .controlSize(.small)
                        .disabled(isWorking)
                    }
                }

                if let noticeMessage {
                    LocalMLXInlineNotice(
                        tone: noticeTone,
                        message: noticeMessage,
                        onDismiss: { self.noticeMessage = nil }
                    )
                }

                searchPanel(for: workspace)
                searchResultsPanel(for: workspace)
                documentsPanel(for: workspace)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: LocalMLXTheme.contentWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background(LocalMLXTheme.canvasBackground)
    }

    private func searchPanel(for workspace: DocumentWorkspace) -> some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            LocalMLXSectionHeader(
                "Search Passages",
                subtitle: "Local BM25 keyword search with optional on-device Apple NaturalLanguage semantic reranking when available."
            )

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    searchField(for: workspace)
                    searchButton(for: workspace)
                }
                VStack(alignment: .trailing, spacing: 8) {
                    searchField(for: workspace)
                    searchButton(for: workspace)
                }
            }

            if isSearching {
                ProgressView("Searching passages…")
                    .controlSize(.small)
            }
        }
        .padding(16)
        .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
    }

    private func searchField(for workspace: DocumentWorkspace) -> some View {
        TextField("Search this workspace", text: $searchText)
            .textFieldStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .localMLXGlass(in: Capsule(), interactive: true)
            .onSubmit { Task { await searchWorkspace(workspace.id) } }
            .disabled(isWorking || isSearching)
    }

    private func searchButton(for workspace: DocumentWorkspace) -> some View {
        Button("Search") {
            Task { await searchWorkspace(workspace.id) }
        }
        .buttonStyle(.borderedProminent)
        .tint(LocalMLXTheme.accent)
        .disabled(searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isWorking || isSearching)
    }

    private func documentsPanel(for workspace: DocumentWorkspace) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            LocalMLXSectionHeader(
                "Documents",
                subtitle: "Add PDF, text, Markdown, CSV, or image files. On-device Vision OCR extracts text from images."
            ) {
                Button {
                    importWorkspaceID = workspace.id
                    isFileImporterPresented = true
                } label: {
                    Label("Add Files", systemImage: "plus")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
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
                .padding(.horizontal, 14)
                .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
            }
        }
    }

    @ViewBuilder
    private func searchResultsPanel(for workspace: DocumentWorkspace) -> some View {
        if !searchResults.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                LocalMLXSectionHeader("Matching Passages") {
                    if let onUseInChat {
                        Button("Use Sources in Chat") {
                            Task { await useSearchResults(in: workspace.id, callback: onUseInChat) }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LocalMLXTheme.accent)
                        .controlSize(.small)
                        .disabled(isWorking || isSearching)
                    }
                }

                VStack(spacing: 0) {
                    ForEach(searchResults) { hit in
                        searchHitCard(hit)
                    }
                }
                .padding(.horizontal, 14)
                .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
            }
        } else if hasSearchedCurrentQuery && !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isWorking && !isSearching {
            ContentUnavailableView(
                "No Matching Passages",
                systemImage: "magnifyingglass",
                description: Text("Try different keywords or run a search across the indexed documents.")
            )
            .frame(minHeight: 130)
            .frame(maxWidth: .infinity)
        }
    }

    private func documentRow(_ document: DocumentWorkspaceDocument) -> some View {
        HStack(spacing: 12) {
            Image(systemName: document.format.symbolName)
                .foregroundStyle(LocalMLXTheme.accent)
                .frame(width: 38, height: 38)
                .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(document.fileName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                LocalMLXFlowLayout(spacing: 8, lineSpacing: 4) {
                    Text(document.format.rawValue.uppercased())
                    Text("Added \(document.addedAt, format: .dateTime.month().day().year())")
                    Text("\(document.segments.count) sections")
                    if document.isTruncated {
                        Label("Text extraction reached its local limit", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(LocalMLXTheme.warningTint)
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
            LocalMLXTheme.hairline.frame(height: 1)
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
            LocalMLXTheme.hairline.frame(height: 1)
        }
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
        defer { isWorking = false }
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
                  searchText == query,
                  !attachments.isEmpty
            else { return }
            callback(attachments, query)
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

@MainActor
private struct WorkspaceNameSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let confirmTitle: LocalizedStringKey
    let symbol: String
    @State private var name: String
    let onSubmitName: (String) -> Void

    init(
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        confirmTitle: LocalizedStringKey,
        initialName: String,
        symbol: String,
        onSubmitName: @escaping (String) -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.confirmTitle = confirmTitle
        self.symbol = symbol
        _name = State(initialValue: initialName)
        self.onSubmitName = onSubmitName
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(LocalMLXTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.large, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.title2.weight(.semibold))
                    Text(subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            TextField("Workspace name", text: $name)
                .textFieldStyle(.roundedBorder)
                .controlSize(.large)
                .onSubmit(submit)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button(confirmTitle) { submit() }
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

    private func submit() {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        onSubmitName(value)
        dismiss()
    }
}
