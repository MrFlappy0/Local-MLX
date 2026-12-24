import Observation
import SwiftUI
import UniformTypeIdentifiers

struct SkillImportPreviewSheet: View {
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
            .localizedNavigationTitle("Review Skill Import")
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

struct GitHubSkillImportSheet: View {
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
            .localizedNavigationTitle("Import from GitHub")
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

struct SkillEditorSheet: View {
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
            .localizedNavigationTitle(initialSkill == nil ? "New Skill" : "Edit Skill")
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
