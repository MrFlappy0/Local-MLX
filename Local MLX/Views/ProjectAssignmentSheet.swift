import SwiftUI

/// Sheet that assigns a conversation to a project and edits the project instruction.
/// Pure presentation: saving is delegated to `onSave`, dismissal to `onCancel`.
struct ProjectAssignmentSheet: View {
    let projects: [String]
    @Binding var projectDraft: String
    @Binding var instructionDraft: String
    let onCancel: () -> Void
    let onSave: (_ project: String, _ instruction: String) -> Void

    var body: some View {
        NavigationStack {
            Form {
                TextField("Project name", text: $projectDraft)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("Project name")
                if !projects.isEmpty {
                    Section("Existing Projects") {
                        ForEach(projects, id: \.self) { project in
                            Button(project) {
                                projectDraft = project
                                instructionDraft = ProjectInstructionStore().instruction(for: project) ?? ""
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
            }
            .formStyle(.grouped)
            .localizedNavigationTitle("Assign Project")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(projectDraft, instructionDraft)
                    }
                }
            }
        }
    }
}

#Preview("Assign Project") {
    @Previewable @State var project = "Thèse"
    @Previewable @State var instruction = "Réponds en français, avec des références."
    ProjectAssignmentSheet(
        projects: ["Thèse", "Voyage"],
        projectDraft: $project,
        instructionDraft: $instruction,
        onCancel: {},
        onSave: { _, _ in }
    )
    .frame(width: 420, height: 360)
}

#Preview("Assign Project, empty") {
    @Previewable @State var project = ""
    @Previewable @State var instruction = ""
    ProjectAssignmentSheet(
        projects: [],
        projectDraft: $project,
        instructionDraft: $instruction,
        onCancel: {},
        onSave: { _, _ in }
    )
    .frame(width: 420, height: 360)
}

#Preview("Assign Project, dark") {
    @Previewable @State var project = "Thèse"
    @Previewable @State var instruction = "Réponds en français, avec des références."
    ProjectAssignmentSheet(
        projects: ["Thèse", "Voyage"],
        projectDraft: $project,
        instructionDraft: $instruction,
        onCancel: {},
        onSave: { _, _ in }
    )
    .frame(width: 420, height: 360)
    .preferredColorScheme(.dark)
}
