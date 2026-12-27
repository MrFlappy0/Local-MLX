import SwiftUI

/// Sheet that assigns a conversation to a project and edits what the project keeps:
/// instruction, default skills and document workspace.
/// Saving is delegated to `onSave`, dismissal to `onCancel`.
struct ProjectAssignmentSheet: View {
    var target = ProjectSheetTarget.create
    let projects: [String]
    let skills: [LocalSkill]
    /// Nil while the workspaces are being read.
    let workspaces: [DocumentWorkspace]?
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
                    .textFieldStyle(.roundedBorder)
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
                        .accessibilityLabel("Project instruction")
                } header: {
                    Text("Project Instruction")
                } footer: {
                    Text("Applied to chats in this project that have no instruction of their own.")
                }
                if !skills.isEmpty {
                    Section {
                        ForEach(skills) { skill in
                            Toggle(skill.name, isOn: isSelected(skill.id))
                        }
                    } header: {
                        Text("Project Skills")
                    } footer: {
                        Text("Applied to chats in this project that have no skills of their own.")
                    }
                }
                if let workspaces {
                    Section {
                        workspacePicker(workspaces)
                    } footer: {
                        Text("Used while a chat of this project is open. Project settings stay on this device.")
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
                        onSave(projectDraft, instructionDraft, setupDraft)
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

    private var title: String.LocalizationValue {
        switch target {
        case .assign: "Assign Project"
        case .create: "New Project"
        case .edit: "Project Settings"
        }
    }

    private func workspacePicker(_ workspaces: [DocumentWorkspace]) -> some View {
        Picker("Document Workspace", selection: $setupDraft.workspaceID) {
            Text("Off").tag(Optional<UUID>.none)
            ForEach(workspaces) { workspace in
                Text(workspace.name).tag(Optional(workspace.id))
            }
            if let missing = setupDraft.workspaceID, !workspaces.contains(where: { $0.id == missing }) {
                Text("Unavailable workspace").tag(Optional(missing))
            }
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

#Preview("Assign Project") {
    @Previewable @State var project = "Thèse"
    @Previewable @State var instruction = "Réponds en français, avec des références."
    @Previewable @State var setup = ProjectSetup()
    ProjectAssignmentSheet(
        target: .create,
        projects: ["Thèse", "Voyage"],
        skills: Array(LocalSkillBuiltIns.all.prefix(3)),
        workspaces: [DocumentWorkspace(name: "Articles")],
        projectDraft: $project,
        instructionDraft: $instruction,
        setupDraft: $setup,
        onCancel: {},
        onSave: { _, _, _ in }
    )
    .frame(width: 420, height: 600)
}

#Preview("Assign Project, empty") {
    @Previewable @State var project = ""
    @Previewable @State var instruction = ""
    @Previewable @State var setup = ProjectSetup()
    ProjectAssignmentSheet(
        target: .create,
        projects: [],
        skills: [],
        workspaces: [],
        projectDraft: $project,
        instructionDraft: $instruction,
        setupDraft: $setup,
        onCancel: {},
        onSave: { _, _, _ in }
    )
    .frame(width: 420, height: 360)
}

#Preview("Assign Project, dark") {
    @Previewable @State var project = "Thèse"
    @Previewable @State var instruction = "Réponds en français, avec des références."
    @Previewable @State var setup = ProjectSetup(workspaceID: UUID())
    ProjectAssignmentSheet(
        target: .create,
        projects: ["Thèse", "Voyage"],
        skills: Array(LocalSkillBuiltIns.all.prefix(3)),
        workspaces: [],
        projectDraft: $project,
        instructionDraft: $instruction,
        setupDraft: $setup,
        onCancel: {},
        onSave: { _, _, _ in }
    )
    .frame(width: 420, height: 600)
    .preferredColorScheme(.dark)
}
