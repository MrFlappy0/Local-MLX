import Observation
import SwiftUI
import UniformTypeIdentifiers

struct SkillsCenterView: View {
    let chatViewModel: LocalChatViewModel?
    let skillStore: LocalSkillStore
    let isEmbeddedInSettings: Bool

    @Environment(\.locale) private var locale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var skills: [LocalSkill] = []
    @State private var selectedSkillID: UUID?
    @State private var showingCompactDetail = false
    @State private var skillPendingDeletion: LocalSkill?
    @State private var isDeleteConfirmationPresented = false
    @State private var searchText = ""
    @State private var selectedFilter: SkillFilter = .all
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var statusBanner: String?

    @State private var isImporterPresented = false
    @State private var pendingImportPreview: LocalSkillImportPreview?
    @State private var isGitHubImportPresented = false
    @State private var gitHubURLDraft = ""
    @State private var isLoadingGitHubImport = false
    @State private var gitHubImportError: String?
    @State private var gitHubFetchTask: Task<Void, Never>?

    @State private var editingSkill: LocalSkill?
    @State private var isNewSkillSheetPresented = false
    @State private var exportDocument: SkillMarkdownExportDocument?
    @State private var exportFilename = "SKILL.md"
    @State private var isExporterPresented = false

    private enum SkillFilter: Hashable {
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

    private var filteredSkills: [LocalSkill] {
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

    private var customSkills: [LocalSkill] {
        filteredSkills.filter { !$0.isBuiltIn }
    }

    private var builtInSkills: [LocalSkill] {
        filteredSkills.filter(\.isBuiltIn)
    }

    private var selectedSkill: LocalSkill? {
        guard let selectedSkillID else { return filteredSkills.first }
        return filteredSkills.first { $0.id == selectedSkillID } ?? filteredSkills.first
    }

    var body: some View {
        Group {
            if isEmbeddedInSettings {
                embeddedListLayout
            } else {
                splitWorkspaceLayout
                    .navigationTitle("Skills")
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

    private var splitWorkspaceLayout: some View {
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
    private var compactDrillDownLayout: some View {
        if showingCompactDetail, let skill = selectedSkill {
            VStack(spacing: 0) {
                HStack {
                    Button {
                        showingCompactDetail = false
                    } label: {
                        Label("All Skills", systemImage: "chevron.left")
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

    private var embeddedListLayout: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            permissionsSafetyNotice

            HStack(spacing: 10) {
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
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .localMLXSurface(cornerRadius: LocalMLXTheme.compactCornerRadius)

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

            skillsFilterBar

            if let errorMessage {
                LocalMLXInlineNotice(
                    tone: .warning,
                    message: errorMessage,
                    onDismiss: { self.errorMessage = nil }
                )
            }
            if let statusBanner {
                LocalMLXInlineNotice(
                    tone: .success,
                    message: statusBanner,
                    onDismiss: { self.statusBanner = nil }
                )
            }

            List {
                if !customSkills.isEmpty {
                    Section("Installed & Custom Skills") {
                        ForEach(customSkills) { skill in
                            skillListRow(skill)
                        }
                    }
                }
                Section("Built-In Skills") {
                    ForEach(builtInSkills) { skill in
                        skillListRow(skill)
                    }
                }
            }
            #if os(macOS)
            .listStyle(.inset)
            #endif
        }
        .padding(20)
    }

    private var permissionsSafetyNotice: some View {
        LocalMLXInlineNotice(
            tone: .info,
            title: "Permissions & Execution Limits",
            message: localizedString(
                "Skills inject Markdown instructions into prompts within your context budget. They cannot run scripts, touch files, or access the network. Any executable script detected in an imported folder or ZIP archive is skipped and never executed.",
                locale: locale
            )
        )
    }

    private var skillsListColumn: some View {
        VStack(spacing: 0) {
            skillsFilterBar
                .padding(.horizontal, 12)
                .padding(.vertical, 10)

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if !customSkills.isEmpty {
                        Text("Installed & Custom")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.top, 8)
                        ForEach(customSkills) { skill in
                            selectableSkillRow(skill)
                        }
                    }

                    if !builtInSkills.isEmpty {
                        Text("Built-In")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.top, 8)
                        ForEach(builtInSkills) { skill in
                            selectableSkillRow(skill)
                        }
                    }
                }
                .padding(8)
            }
            .overlay {
                if !isLoading && filteredSkills.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                }
            }
        }
    }

    private var skillsFilterBar: some View {
        LocalMLXFlowLayout(spacing: 6, lineSpacing: 6) {
            LocalMLXFilterChip(title: "All", isSelected: selectedFilter == .all) {
                selectedFilter = .all
            }
            LocalMLXFilterChip(title: "Favorites", isSelected: selectedFilter == .favorites) {
                selectedFilter = .favorites
            }
            LocalMLXFilterChip(title: "Enabled", isSelected: selectedFilter == .enabled) {
                selectedFilter = .enabled
            }
            ForEach(LocalSkillCategory.allCases) { category in
                LocalMLXFilterChip(
                    verbatim: category.displayTitle,
                    isSelected: selectedFilter == .category(category)
                ) {
                    selectedFilter = .category(category)
                }
            }
        }
    }

    private func selectableSkillRow(_ skill: LocalSkill) -> some View {
        let isSelected = selectedSkill?.id == skill.id
        return Button {
            selectedSkillID = skill.id
            showingCompactDetail = true
        } label: {
            skillListRow(skill)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    isSelected ? LocalMLXTheme.accentWash : Color.clear,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func skillListRow(_ skill: LocalSkill) -> some View {
        let isAttached = chatViewModel?.activeSkillIDs.contains(skill.id) == true
        return HStack(spacing: 10) {
            Image(systemName: skill.category.symbolName)
                .foregroundStyle(skill.isEnabled ? LocalMLXTheme.accent : .secondary)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(skill.name)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    if skill.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                    if isAttached {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption2)
                            .foregroundStyle(LocalMLXTheme.accent)
                    }
                    if !skill.unsupportedScripts.isEmpty {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .help("Contains unsupported scripts that are never executed.")
                    }
                }
                Text(skill.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if isEmbeddedInSettings {
                Toggle("", isOn: Binding(
                    get: { skill.isEnabled },
                    set: { _ in Task { await toggleEnabled(skill.id) } }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .accessibilityLabel(localizedString("Enable \(skill.name)", locale: locale))
            } else {
                Text("~\(skill.estimatedTokenCount) tok")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
        }
        .opacity(skill.isEnabled ? 1 : 0.6)
        .contextMenu {
            if let chatViewModel, skill.isEnabled {
                Button(isAttached ? "Remove from Active Chat" : "Use in Active Chat") {
                    Task { await chatViewModel.toggleConversationSkill(skill.id) }
                }
            }
            Button(skill.isEnabled ? "Disable" : "Enable") {
                Task { await toggleEnabled(skill.id) }
            }
            Button(skill.isFavorite ? "Unfavorite" : "Favorite") {
                Task { await toggleFavorite(skill.id) }
            }
            Divider()
            Button("Duplicate") {
                Task { await duplicateSkill(skill.id) }
            }
            Button("Export SKILL.md…") {
                exportSkill(skill)
            }
            if !skill.isBuiltIn {
                Button("Edit…") {
                    editingSkill = skill
                }
                Button("Delete", role: .destructive) {
                    skillPendingDeletion = skill
                    isDeleteConfirmationPresented = true
                }
            }
        }
    }

    @ViewBuilder
    private var skillDetailColumn: some View {
        if let skill = selectedSkill {
            skillDetailContent(skill)
        } else {
            VStack(spacing: LocalMLXTheme.Spacing.lg) {
                permissionsSafetyNotice
                    .frame(maxWidth: 580)
                ContentUnavailableView(
                    "Select a Skill",
                    systemImage: "sparkles.rectangle.stack",
                    description: Text("Choose a built-in or imported skill to inspect its instructions, context budget, and security status.")
                )
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func skillDetailContent(_ skill: LocalSkill) -> some View {
        let isAttached = chatViewModel?.activeSkillIDs.contains(skill.id) == true
        return Form {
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

            Section {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        skillIdentity(skill)
                        Spacer(minLength: 8)
                        skillEnabledToggle(skill)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        skillIdentity(skill)
                        skillEnabledToggle(skill)
                    }
                }

                LocalMLXFlowLayout(spacing: 8, lineSpacing: 8) {
                    skillActionButtons(for: skill, isAttached: isAttached)
                }
            }

            Section("Permissions & Safety") {
                permissionsSafetyNotice
                if !skill.unsupportedScripts.isEmpty {
                    LocalMLXInlineNotice(
                        tone: .warning,
                        title: "Scripts Ignored",
                        message: localizedString(
                            "Unsupported scripts ignored (never executed): \(skill.unsupportedScripts.joined(separator: ", "))",
                            locale: locale
                        )
                    )
                }
            }

            Section("Metadata & Context Budget") {
                LabeledContent("Category", value: skill.category.displayTitle)
                LabeledContent("Estimated Context", value: "~\(skill.estimatedTokenCount) tokens (\(skill.totalCharacterCount) chars)")
                if let version = skill.version {
                    LabeledContent("Version", value: version)
                }
                if let author = skill.author {
                    LabeledContent("Author", value: author)
                }
                if let source = skill.sourceDescription {
                    LabeledContent("Source", value: source)
                }
                if !skill.tags.isEmpty {
                    LabeledContent("Tags", value: skill.tags.joined(separator: ", "))
                }
                if !skill.requiredCapabilities.isEmpty {
                    LabeledContent("Declared Capabilities", value: skill.requiredCapabilities.joined(separator: ", "))
                }
            }

            Section("Instructions") {
                Text(skill.instructions)
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !skill.references.isEmpty {
                Section("Supporting References (\(skill.references.count))") {
                    ForEach(skill.references) { reference in
                        DisclosureGroup("\(reference.fileName) (\(reference.characterCount) chars)") {
                            Text(reference.content)
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func skillIdentity(_ skill: LocalSkill) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: skill.category.symbolName)
                .font(.title2)
                .foregroundStyle(LocalMLXTheme.accent)
                .frame(width: 44, height: 44)
                .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                LocalMLXFlowLayout(spacing: 8, lineSpacing: 4) {
                    Text(skill.name)
                        .font(.title3.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    if skill.isBuiltIn {
                        LocalMLXStatusPill(title: "Built-In", symbol: "checkmark.seal", tint: .secondary)
                    }
                }
                Text(skill.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func skillEnabledToggle(_ skill: LocalSkill) -> some View {
        Toggle("Enabled", isOn: Binding(
            get: { skill.isEnabled },
            set: { _ in Task { await toggleEnabled(skill.id) } }
        ))
        .toggleStyle(.switch)
    }

    @ViewBuilder
    private func skillActionButtons(for skill: LocalSkill, isAttached: Bool) -> some View {
        if let chatViewModel {
            Button {
                Task { await chatViewModel.toggleConversationSkill(skill.id) }
            } label: {
                Label(
                    isAttached ? "Active in Current Chat" : "Attach to Current Chat",
                    systemImage: isAttached ? "checkmark.circle.fill" : "plus.bubble"
                )
            }
            .buttonStyle(.borderedProminent)
            .tint(isAttached ? .green : LocalMLXTheme.accent)
            .disabled(!skill.isEnabled)
        }

        Button {
            Task { await toggleFavorite(skill.id) }
        } label: {
            Label(
                skill.isFavorite ? "Favorited" : "Favorite",
                systemImage: skill.isFavorite ? "star.fill" : "star"
            )
        }
        .buttonStyle(.bordered)

        Button("Duplicate") {
            Task { await duplicateSkill(skill.id) }
        }
        .buttonStyle(.bordered)

        Button("Export…") {
            exportSkill(skill)
        }
        .buttonStyle(.bordered)

        if !skill.isBuiltIn {
            Button("Edit") {
                editingSkill = skill
            }
            .buttonStyle(.bordered)

            Button("Remove", role: .destructive) {
                skillPendingDeletion = skill
                isDeleteConfirmationPresented = true
            }
            .buttonStyle(.bordered)
        }
    }

    private func reloadSkills() async {
        isLoading = true
        defer { isLoading = false }
        do {
            skills = try await skillStore.load()
            if selectedSkillID == nil {
                selectedSkillID = skills.first?.id
            }
            await chatViewModel?.refreshSkills()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func toggleEnabled(_ id: UUID) async {
        do {
            skills = try await skillStore.toggleEnabled(id: id)
            await chatViewModel?.refreshSkills()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func toggleFavorite(_ id: UUID) async {
        do {
            skills = try await skillStore.toggleFavorite(id: id)
            await chatViewModel?.refreshSkills()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func duplicateSkill(_ id: UUID) async {
        do {
            let result = try await skillStore.duplicateSkill(id: id)
            skills = result.all
            selectedSkillID = result.created.id
            await chatViewModel?.refreshSkills()
            statusBanner = localizedString("Duplicated \"\(result.created.name)\".", locale: locale)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteSkill(_ id: UUID) async {
        do {
            skills = try await skillStore.deleteSkill(id: id)
            if selectedSkillID == id {
                selectedSkillID = skills.first?.id
                showingCompactDetail = false
            }
            await chatViewModel?.refreshSkills()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func saveSkill(_ skill: LocalSkill) async {
        do {
            skills = try await skillStore.saveSkill(skill)
            selectedSkillID = skill.id
            await chatViewModel?.refreshSkills()
            statusBanner = localizedString("Saved \"\(skill.name)\".", locale: locale)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func prepareImportPreview(from url: URL) async {
        do {
            pendingImportPreview = try await skillStore.importPreview(from: url)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func startGitHubFetch(_ url: URL) {
        gitHubFetchTask?.cancel()
        gitHubImportError = nil
        isLoadingGitHubImport = true
        gitHubFetchTask = Task { @MainActor in
            defer {
                isLoadingGitHubImport = false
                gitHubFetchTask = nil
            }
            do {
                let preview = try await skillStore.importPreview(fromGitHubURL: url)
                guard !Task.isCancelled else { return }
                isGitHubImportPresented = false
                pendingImportPreview = preview
            } catch is CancellationError {
                return
            } catch {
                gitHubImportError = error.localizedDescription
            }
        }
    }

    private func cancelGitHubFetch() {
        gitHubFetchTask?.cancel()
        gitHubFetchTask = nil
        isLoadingGitHubImport = false
    }

    private func commitImport(_ preview: LocalSkillImportPreview) async {
        do {
            let result = try await skillStore.commitImport(preview)
            skills = result.all
            selectedSkillID = result.imported.id
            await chatViewModel?.refreshSkills()
            statusBanner = localizedString("Imported skill \"\(result.imported.name)\".", locale: locale)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func exportSkill(_ skill: LocalSkill) {
        let markdown = skillStore.exportMarkdown(for: skill)
        exportDocument = SkillMarkdownExportDocument(text: markdown)
        exportFilename = "\(skill.slug)-SKILL.md"
        isExporterPresented = true
    }
}

private struct SkillImportPreviewSheet: View {
    @Environment(\.locale) private var locale
    @State private var preview: LocalSkillImportPreview
    let onConfirm: (LocalSkillImportPreview) -> Void
    let onCancel: () -> Void

    init(
        preview: LocalSkillImportPreview,
        onConfirm: @escaping (LocalSkillImportPreview) -> Void,
        onCancel: @escaping () -> Void
    ) {
        _preview = State(initialValue: preview)
        self.onConfirm = onConfirm
        self.onCancel = onCancel
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Safety Check") {
                    LocalMLXInlineNotice(
                        tone: preview.proposedSkill.unsupportedScripts.isEmpty ? .info : .warning,
                        title: preview.proposedSkill.unsupportedScripts.isEmpty
                            ? "Markdown Instructions Only"
                            : "Unsupported Scripts Detected & Blocked",
                        message: preview.proposedSkill.unsupportedScripts.isEmpty
                            ? localizedString(
                                "Imported skills add Markdown instructions to chat prompts only. Scripts are never executed automatically and no OS permissions are granted.",
                                locale: locale
                            )
                            : localizedString(
                                "Executable scripts (\(preview.proposedSkill.unsupportedScripts.joined(separator: ", "))) are excluded from import and will never be executed.",
                                locale: locale
                            )
                    )
                }

                Section("Skill Metadata") {
                    TextField("Name", text: $preview.proposedSkill.name)
                    LabeledContent("Summary", value: preview.proposedSkill.summary)
                    LabeledContent("Category", value: preview.proposedSkill.category.displayTitle)
                    if let source = preview.proposedSkill.sourceDescription {
                        LabeledContent("Source", value: source)
                    }
                    LabeledContent("Estimated Context", value: "~\(preview.proposedSkill.estimatedTokenCount) tokens")
                }

                if !preview.warnings.isEmpty {
                    Section("Validation Warnings") {
                        ForEach(preview.warnings, id: \.self) { warning in
                            Label(warning, systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }

                Section("Included Files (\(preview.includedFiles.count))") {
                    ForEach(preview.includedFiles, id: \.self) { file in
                        Text(file)
                            .font(.caption.monospaced())
                    }
                }

                Section("Instructions Preview") {
                    Text(preview.proposedSkill.instructions)
                        .font(.caption.monospaced())
                        .lineLimit(12)
                        .textSelection(.enabled)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Review Skill Import")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import Skill") {
                        onConfirm(preview)
                    }
                    .disabled(preview.proposedSkill.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 540, minHeight: 500)
        #endif
    }
}

private struct GitHubSkillImportSheet: View {
    @Binding var urlText: String
    let isLoading: Bool
    let errorMessage: String?
    let onFetchPreview: (URL) -> Void
    let onCancel: () -> Void

    private var validURL: URL? {
        URL(string: urlText.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Public GitHub SKILL.md URL") {
                    TextField("https://github.com/owner/repo/blob/main/SKILL.md", text: $urlText)
                        .textFieldStyle(.roundedBorder)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        #endif
                        .disabled(isLoading)
                    Text("Local MLX fetches only the Markdown file for preview before saving. No scripts are downloaded or executed.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if isLoading {
                    Section {
                        HStack(spacing: 10) {
                            ProgressView()
                                .controlSize(.small)
                            Text("Fetching SKILL.md from GitHub…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if let errorMessage {
                    Section {
                        LocalMLXInlineNotice(
                            tone: .error,
                            title: "Couldn't Fetch Skill",
                            message: errorMessage,
                            actionTitle: validURL != nil ? "Retry" : nil,
                            onAction: validURL.map { target in
                                { onFetchPreview(target) }
                            }
                        )
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Import from GitHub")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isLoading ? "Fetching…" : "Preview") {
                        if let validURL {
                            onFetchPreview(validURL)
                        }
                    }
                    .disabled(isLoading || validURL == nil)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 500, minHeight: 280)
        #endif
    }
}

private struct SkillEditorSheet: View {
    let initialSkill: LocalSkill?
    let onSave: (LocalSkill) -> Void
    let onCancel: () -> Void

    @State private var name: String
    @State private var summary: String
    @State private var category: LocalSkillCategory
    @State private var tagsText: String
    @State private var instructions: String

    init(initialSkill: LocalSkill?, onSave: @escaping (LocalSkill) -> Void, onCancel: @escaping () -> Void) {
        self.initialSkill = initialSkill
        self.onSave = onSave
        self.onCancel = onCancel
        _name = State(initialValue: initialSkill?.name ?? "")
        _summary = State(initialValue: initialSkill?.summary ?? "")
        _category = State(initialValue: initialSkill?.category ?? .custom)
        _tagsText = State(initialValue: initialSkill?.tags.joined(separator: ", ") ?? "")
        _instructions = State(initialValue: initialSkill?.instructions ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Details") {
                    TextField("Skill name", text: $name)
                    TextField("Short description", text: $summary)
                    Picker("Category", selection: $category) {
                        ForEach(LocalSkillCategory.allCases) { item in
                            Text(item.displayTitle).tag(item)
                        }
                    }
                    TextField("Tags (comma-separated)", text: $tagsText)
                }

                Section("Instructions") {
                    TextEditor(text: $instructions)
                        .font(.callout.monospaced())
                        .frame(minHeight: 200)
                }
            }
            .formStyle(.grouped)
            .navigationTitle(initialSkill == nil ? "New Skill" : "Edit Skill")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let tags = tagsText
                            .split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        let trimmedSummary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
                        let trimmedInstructions = instructions.trimmingCharacters(in: .whitespacesAndNewlines)
                        var updated = initialSkill ?? LocalSkill(
                            name: trimmedName,
                            summary: trimmedSummary.isEmpty ? trimmedName : trimmedSummary,
                            instructions: trimmedInstructions,
                            category: category,
                            tags: tags,
                            sourceDescription: "User created"
                        )
                        updated.name = trimmedName
                        updated.slug = LocalSkill.makeSlug(from: trimmedName)
                        updated.summary = trimmedSummary.isEmpty ? trimmedName : trimmedSummary
                        updated.category = category
                        updated.tags = tags
                        updated.instructions = trimmedInstructions
                        onSave(updated)
                    }
                    .disabled(
                        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 460)
        #endif
    }
}

@Observable
final class SkillMarkdownExportDocument: WritableDocument {
    static let writableContentTypes: [UTType] = [.markdown, .plainText]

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

#Preview("Skills Center") {
    let tempURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("LocalMLXSkillsPreview-\(UUID().uuidString)", isDirectory: true)
    NavigationStack {
        SkillsCenterView(
            chatViewModel: nil,
            skillStore: LocalSkillStore(rootURL: tempURL),
            previewSkills: LocalSkillBuiltIns.all
        )
    }
    #if os(macOS)
    .frame(width: 900, height: 580)
    #endif
}
