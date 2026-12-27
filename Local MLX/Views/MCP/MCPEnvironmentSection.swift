import SwiftUI

/// One row of the editor. The value is only what was just typed: saved ones are never read back.
nonisolated struct MCPEnvironmentVariable: Identifiable {
    let id = UUID()
    var name = ""
    var value = ""

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var trimmedValue: String { value.trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// The environment variables of a stdio server.
struct MCPEnvironmentSection: View {
    @Binding var variables: [MCPEnvironmentVariable]
    let storedNames: Set<String>
    let problem: String?

    var body: some View {
        Section("Environment Variables") {
            ForEach($variables) { $variable in
                HStack(spacing: 8) {
                    TextField("Variable name", text: $variable.name, prompt: Text("Variable name"))
                        .labelsHidden()
                        .font(.body.monospaced())
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                    SecureField(
                        "Value",
                        text: $variable.value,
                        prompt: storedNames.contains(variable.trimmedName) ? Text("Saved in Keychain") : Text("Value")
                    )
                    .labelsHidden()
                    Button("Remove Variable", systemImage: "minus.circle", role: .destructive) {
                        let id = variable.id
                        variables.removeAll { $0.id == id }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .localMLXTouchTarget()
                }
            }
            Button("Add Variable", systemImage: "plus") {
                variables.append(MCPEnvironmentVariable())
            }
            if let problem {
                Text(verbatim: problem)
                    .font(.caption)
                    .foregroundStyle(LocalMLXTheme.warningTint)
            }
            Text("Values are stored in the Keychain on this device and are never exported. Leave a saved value empty to keep it.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
