import Observation
import SwiftUI
import UniformTypeIdentifiers

struct SkillsCenterView: View {
    let chatViewModel: LocalChatViewModel?
    let skillStore: LocalSkillStore
    let isEmbeddedInSettings: Bool

    @Environment(\.locale) var locale
    @Environment(\.horizontalSizeClass) var horizontalSizeClass

    @State var skills: [LocalSkill] = []
    @State var selectedSkillID: UUID?
    @State var showingCompactDetail = false
    @State var skillPendingDeletion: LocalSkill?
    @State var isDeleteConfirmationPresented = false
    @State var searchText = ""
    @State var selectedFilter: SkillFilter = .all
    @State var isLoading = true
    @State var errorMessage: String?
    @State var statusBanner: String?

    @State var isImporterPresented = false
    @State var pendingImportPreview: LocalSkillImportPreview?
    @State var isGitHubImportPresented = false
    @State var gitHubURLDraft = ""
    @State var isLoadingGitHubImport = false
    @State var gitHubImportError: String?
    @State var gitHubFetchTask: Task<Void, Never>?

    @State var editingSkill: LocalSkill?
    @State var isNewSkillSheetPresented = false
    @State var exportDocument: SkillMarkdownExportDocument?
    @State var exportFilename = "SKILL.md"
    @State var isExporterPresented = false

    enum SkillFilter: Hashable {
        case all
        case favorites
        case enabled
        case category(LocalSkillCategory)
    }

    init(
        chatViewModel: LocalChatViewModel? = nil,
        skillStore: LocalSkillStore = .shared,
        isEmbeddedInSettings: Bool = false,
        previewSkills: [LocalSkill]? = nil
    ) {
        self.chatViewModel = chatViewModel
        self.skillStore = skillStore
        self.isEmbeddedInSettings = isEmbeddedInSettings
        if let previewSkills {
            _skills = State(initialValue: previewSkills)
            _selectedSkillID = State(initialValue: previewSkills.first?.id)
            _isLoading = State(initialValue: false)
        }
    }

    var filteredSkills: [LocalSkill] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return skills.filter { skill in
            switch selectedFilter {
            case .all:
                break
            case .favorites:
                guard skill.isFavorite else { return false }
            case .enabled:
                guard skill.isEnabled else { return false }
            case .category(let cat):
                guard skill.category == cat else { return false }
            }
            guard !query.isEmpty else { return true }
            return skill.name.localizedStandardContains(query)
                || skill.summary.localizedStandardContains(query)
                || skill.tags.contains(where: { $0.localizedStandardContains(query) })
        }
    }

    var customSkills: [LocalSkill] {
        filteredSkills.filter { !$0.isBuiltIn }
    }

    var builtInSkills: [LocalSkill] {
        filteredSkills.filter(\.isBuiltIn)
    }

    var selectedSkill: LocalSkill? {
        guard let selectedSkillID else { return filteredSkills.first }
        return filteredSkills.first { $0.id == selectedSkillID } ?? filteredSkills.first
    }

    var body: some View {
        Group {
            if isEmbeddedInSettings {
                embeddedListLayout
            } else {
                splitWorkspaceLayout
                    .localizedNavigationTitle("Skills")
                    .searchable(text: $searchText, prompt: "Search skills, tags, or descriptions")
                    .toolbar {
                        ToolbarItemGroup(placement: .automatic) {
                            Menu {
                                Button {
                                    isImporterPresented = true
                                } label: {
                                    Label("Import File, Folder, or ZIP…", systemImage: "square.and.arrow.down")
                                }
                                Button {
                                    gitHubURLDraft = ""
                                    gitHubImportError = nil
                                    isGitHubImportPresented = true
                                } label: {
                                    Label("Import from GitHub URL…", systemImage: "link")
                                }
                            } label: {
                                Label("Import Skill", systemImage: "square.and.arrow.down")
                            }

                            Button {
                                isNewSkillSheetPresented = true
                            } label: {
                                Label("New Skill", systemImage: "plus")
                            }
                        }
                    }
            }
        }
        .task {
            if skills.isEmpty {
                await reloadSkills()
            }
        }
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [.folder, .zip, .plainText, UTType(filenameExtension: "md") ?? .plainText],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                Task { await prepareImportPreview(from: url) }
            case .failure(let error):
                let nsError = error as NSError
                guard !(nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError) else {
                    return
                }
                errorMessage = error.localizedDescription
            }
        }
        .fileExporter(
            isPresented: $isExporterPresented,
            document: exportDocument,
            contentType: .markdown,
            defaultFilename: exportFilename
        ) { result in
            if case .failure(let error) = result {
                errorMessage = error.localizedDescription
            }
            exportDocument = nil
        }
        .sheet(item: $pendingImportPreview) { preview in
            SkillImportPreviewSheet(
                preview: preview,
                onConfirm: { finalPreview in
                    pendingImportPreview = nil
                    Task { await commitImport(finalPreview) }
                },
                onCancel: {
                    pendingImportPreview = nil
                }
            )
        }
        .sheet(isPresented: $isGitHubImportPresented, onDismiss: {
            cancelGitHubFetch()
        }) {
            GitHubSkillImportSheet(
                urlText: $gitHubURLDraft,
                isLoading: isLoadingGitHubImport,
                errorMessage: gitHubImportError,
                onFetchPreview: { url in
                    startGitHubFetch(url)
                },
                onCancel: {
                    cancelGitHubFetch()
                    isGitHubImportPresented = false
                }
            )
        }
        .sheet(isPresented: $isNewSkillSheetPresented) {
            SkillEditorSheet(
                initialSkill: nil,
                onSave: { newSkill in
                    isNewSkillSheetPresented = false
                    Task { await saveSkill(newSkill) }
                },
                onCancel: {
                    isNewSkillSheetPresented = false
                }
            )
        }
        .sheet(item: $editingSkill) { skill in
            SkillEditorSheet(
                initialSkill: skill,
                onSave: { updated in
                    editingSkill = nil
                    Task { await saveSkill(updated) }
                },
                onCancel: {
                    editingSkill = nil
                }
            )
        }
        .confirmationDialog(
            "Delete this skill?",
            isPresented: $isDeleteConfirmationPresented,
            presenting: skillPendingDeletion
        ) { skill in
            Button("Delete Skill", role: .destructive) {
                skillPendingDeletion = nil
                Task { await deleteSkill(skill.id) }
            }
            Button("Cancel", role: .cancel) {
                skillPendingDeletion = nil
            }
        } message: { skill in
            Text("This permanently removes \"\(skill.name)\" from Local MLX.")
        }
    }

    var splitWorkspaceLayout: some View {
        #if os(macOS)
        ViewThatFits(in: .horizontal) {
            HSplitView {
                skillsListColumn
                    .frame(minWidth: 260, idealWidth: 310, maxWidth: 380)

                skillDetailColumn
                    .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
            }

            compactDrillDownLayout
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LocalMLXTheme.canvasBackground)
        #else
        Group {
            if horizontalSizeClass == .compact {
                compactDrillDownLayout
            } else {
                HStack(spacing: 0) {
                    skillsListColumn
                        .frame(minWidth: 260, idealWidth: 300, maxWidth: 340)

                    Divider()

                    skillDetailColumn
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LocalMLXTheme.canvasBackground)
        #endif
    }

    @ViewBuilder
    var compactDrillDownLayout: some View {
        if showingCompactDetail, let skill = selectedSkill {
            VStack(spacing: 0) {
                HStack {
                    Button {
                        showingCompactDetail = false
                    } label: {
                        Label("All Skills", systemImage: "chevron.backward")
                            #if os(iOS)
                            .frame(minHeight: 44)
                            #endif
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                Divider()
                skillDetailContent(skill)
            }
        } else {
            skillsListColumn
        }
    }

    private var skillSearchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("Search skills, tags, or descriptions", text: $searchText)
                .textFieldStyle(.plain)
                .accessibilityLabel("Search skills, tags, or descriptions")
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .localMLXTouchTarget()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .localMLXGlass(in: Capsule(), interactive: true)
    }

    @ViewBuilder
    private var skillActionButtons: some View {
        Menu {
            Button {
                isImporterPresented = true
            } label: {
                Label("Import File, Folder, or ZIP…", systemImage: "square.and.arrow.down")
            }
            Button {
                gitHubURLDraft = ""
                gitHubImportError = nil
                isGitHubImportPresented = true
            } label: {
                Label("Import from GitHub URL…", systemImage: "link")
            }
        } label: {
            Label("Import Skill", systemImage: "square.and.arrow.down")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)

        Button {
            isNewSkillSheetPresented = true
        } label: {
            Label("New Skill", systemImage: "plus")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    var embeddedListLayout: some View {
        Form {
            Section {
                // Narrow screens put the search field above the actions instead of truncating both.
                #if os(iOS)
                VStack(alignment: .leading, spacing: 10) {
                    skillSearchField
                    HStack(spacing: 10) { skillActionButtons }
                }
                #else
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        skillSearchField
                            .frame(minWidth: 260)
                        skillActionButtons
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        skillSearchField
                        HStack(spacing: 10) { skillActionButtons }
                    }
                }
                #endif
                skillsFilterBar
            }

            if let errorMessage {
                Section {
                    LocalMLXInlineNotice(
                        tone: .warning,
                        message: errorMessage,
                        onDismiss: { self.errorMessage = nil }
                    )
                }
            }
            if let statusBanner {
                Section {
                    LocalMLXInlineNotice(
                        tone: .success,
                        message: statusBanner,
                        onDismiss: { self.statusBanner = nil }
                    )
                }
            }

            if !customSkills.isEmpty {
                Section("Installed & Custom Skills") {
                    ForEach(customSkills) { skill in
                        skillListRow(skill)
                    }
                }
            }
            if !builtInSkills.isEmpty {
                Section("Built-In Skills") {
                    ForEach(builtInSkills) { skill in
                        skillListRow(skill)
                    }
                }
            }
            if !isLoading && filteredSkills.isEmpty {
                Section {
                    emptySkillsState
                }
            }

            Section {
                permissionsSafetyText
            }
        }
        .formStyle(.grouped)
    }

}
