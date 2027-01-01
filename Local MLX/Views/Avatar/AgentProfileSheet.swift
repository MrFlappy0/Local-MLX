import SwiftUI

/// What the assistant is called, how it talks, what it is told and what it may call on its own.
struct AgentProfileSheet: View {
    @State private var profile = AgentProfile.saved()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $profile.name, prompt: Text("No name"))
                    Picker("Tone", selection: $profile.tone) {
                        ForEach(AgentProfile.Tone.allCases, id: \.self) { tone in
                            tone.title.tag(tone)
                        }
                    }
                }
                Section {
                    TextEditor(text: $profile.instructions)
                        .frame(minHeight: 110)
                        .scrollContentBackground(.hidden)
                        .accessibilityLabel("Instructions")
                } header: {
                    Text("Instructions")
                } footer: {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Added to every chat, before that chat’s own instruction.")
                        Spacer()
                        // Longer text is cut, so the room left has to be visible.
                        Text(verbatim: "\(profile.instructions.count) / \(AgentProfile.instructionsLimit)")
                            .monospacedDigit()
                    }
                }
                Section {
                    ForEach(AgentProfile.Tool.allCases, id: \.self) { tool in
                        Toggle(isOn: allowed(tool)) { tool.title }
                    }
                } header: {
                    Text("Allowed Tools")
                } footer: {
                    Text("What the assistant may call on its own. Each tool also needs to be turned on, and the buttons you press still work.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Assistant Profile")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(width: 520, height: 600)
        #endif
        .onChange(of: profile) { _, changed in
            var limited = changed
            limited.name = String(limited.name.prefix(AgentProfile.nameLimit))
            limited.instructions = String(limited.instructions.prefix(AgentProfile.instructionsLimit))
            if limited != changed { profile = limited }
            UserDefaults.standard.set(limited.data, forKey: AgentProfile.storageKey)
        }
    }

    private func allowed(_ tool: AgentProfile.Tool) -> Binding<Bool> {
        Binding(
            get: { profile.allows(tool) },
            set: { isOn in
                if isOn {
                    profile.allowedTools.insert(tool)
                } else {
                    profile.allowedTools.remove(tool)
                }
            }
        )
    }
}

private extension AgentProfile.Tone {
    var title: Text {
        switch self {
        case .standard: Text("Default")
        case .friendly: Text("Friendly")
        case .concise: Text("Concise")
        case .formal: Text("Formal")
        case .playful: Text("Playful")
        case .teacher: Text("Teacher")
        }
    }
}

private extension AgentProfile.Tool {
    var title: Text {
        switch self {
        case .webSearch: Text("Web Search")
        case .documents: Text("Workspace documents")
        case .mcp: Text("MCP servers")
        case .agenda: Text("Calendar and Reminders")
        }
    }
}

#Preview {
    AgentProfileSheet()
}
