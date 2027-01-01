import SwiftUI

/// Sheet that assigns a conversation to a project and edits what the project keeps:
/// instruction, documents, memory and default skills.
/// Saving is delegated to `onSave`, dismissal to `onCancel`.
struct ProjectAssignmentSheet: View {
    var target = ProjectSheetTarget.create
    let projects: [String]
    let skills: [LocalSkill]
    let documentStore: LocalDocumentWorkspaceStore
    let memoryStore: LocalMemoryStore
    @Binding var projectDraft: String
    @Binding var instructionDraft: String
    @Binding var setupDraft: ProjectSetup
    let onCancel: () -> Void
    let onSave: (_ project: String, _ instruction: String, _ setup: ProjectSetup) -> Void

    /// The drafts as last read from a project, to tell them from what the user typed.
    @State private var loadedInstruction: String?
    @State private var loadedSetup: ProjectSetup?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Project name", text: $projectDraft)
                    .accessibilityLabel("Project name")
                    // Renaming would leave the chats under the old name.
                    .disabled(isEditing)
                if isAssigning, !projects.isEmpty {
                    Section("Existing Projects") {
                        ForEach(projects, id: \.self) { project in
                            Button(project) {
                                projectDraft = project
                                load(project)
                            }
                        }
                    }
                }
                Section {
                    TextField("Project instruction", text: $instructionDraft, axis: .vertical)
                        .lineLimit(3...8)
                        // The section header already names it; a Mac form would repeat it.
                        .labelsHidden()
                        .accessibilityLabel("Project instruction")
                } header: {
                    Text("Project Instruction")
                } footer: {
                    Text("Applied to chats in this project that have no instruction of their own.")
                }
                ProjectDocumentsSection(
                    store: documentStore,
                    projectName: projectName,
                    workspaceID: $setupDraft.workspaceID
                )
                ProjectMemorySection(
                    store: memoryStore,
                    projectName: projectName,
                    usesOwnMemory: $setupDraft.usesOwnMemory
                )
                if !skills.isEmpty {
                    Section {
                        ForEach(skills) { skill in
                            Toggle(skill.name, isOn: isSelected(skill.id))
                        }
                    } header: {
                        Text("Project Skills")
                    } footer: {
                        Text("Applied to chats in this project that have no skills of their own. Instruction, documents and skills stay on this device.")
                    }
                }
            }
            .formStyle(.grouped)
            .localizedNavigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(projectDraft, instructionDraft, savedSetup)
                    }
                    // Saving a chat with no name takes it out of its project; a new project needs one.
                    .disabled(!isAssigning && projectDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .onAppear {
            loadedInstruction = instructionDraft
            loadedSetup = setupDraft
        }
        .onChange(of: projectDraft) {
            // Typing the name of a known project shows its settings instead of overwriting them on save.
            let name = projectDraft.trimmingCharacters(in: .whitespacesAndNewlines)
            guard projects.contains(name),
                  instructionDraft == loadedInstruction,
                  setupDraft == loadedSetup
            else { return }
            load(name)
        }
    }

    private var isAssigning: Bool {
        if case .assign = target { true } else { false }
    }

    private var isEditing: Bool {
        if case .edit = target { true } else { false }
    }

    private var projectName: String {
        projectDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// iCloud may have given the project its own memory while the sheet was open:
    /// an untouched choice must not turn it back off.
    private var savedSetup: ProjectSetup {
        var setup = setupDraft
        if setup.usesOwnMemory == loadedSetup?.usesOwnMemory,
           ProjectSetupStore().setup(for: projectName).usesOwnMemory {
            setup.usesOwnMemory = true
        }
        return setup
    }

    private var title: String.LocalizationValue {
        switch target {
        case .assign: "Assign Project"
        case .create: "New Project"
        case .edit: "Project Settings"
        }
    }

    private func load(_ project: String) {
        instructionDraft = ProjectInstructionStore().instruction(for: project) ?? ""
        setupDraft = ProjectSetupStore().setup(for: project)
        loadedInstruction = instructionDraft
        loadedSetup = setupDraft
    }

    private func isSelected(_ skillID: UUID) -> Binding<Bool> {
        Binding(
            get: { setupDraft.skillIDs.contains(skillID) },
            set: { isOn in
                setupDraft.skillIDs.removeAll { $0 == skillID }
                if isOn {
                    setupDraft.skillIDs.append(skillID)
                }
            }
        )
    }
}

private struct ProjectSheetPreview: View {
    @State var project: String
    @State var instruction: String
    @State var setup: ProjectSetup
    private let dependencies = AppDependencies.isolated(
        in: FileManager.default.temporaryDirectory.appending(path: "ProjectSheetPreview")
    )

    var body: some View {
        ProjectAssignmentSheet(
            target: .create,
            projects: ["Thèse", "Voyage"],
            skills: Array(LocalSkillBuiltIns.all.prefix(3)),
            documentStore: dependencies.documentStore,
            memoryStore: dependencies.memoryStore,
            projectDraft: $project,
            instructionDraft: $instruction,
            setupDraft: $setup,
            onCancel: {},
            onSave: { _, _, _ in }
        )
    }
}

#Preview("Project settings") {
    ProjectSheetPreview(
        project: "Thèse",
        instruction: "Réponds en français, avec des références.",
        setup: ProjectSetup(usesOwnMemory: true)
    )
    #if os(macOS)
    .frame(width: 420, height: 720)
    #endif
}

#Preview("Project settings, new") {
    ProjectSheetPreview(project: "", instruction: "", setup: ProjectSetup())
        #if os(macOS)
        .frame(width: 420, height: 720)
        #endif
}
