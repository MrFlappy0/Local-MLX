import SwiftUI

struct MCPServerEditorSheet: View {
    let initialServer: LocalMCPServerConfiguration?
    /// A server not saved yet, possibly filled in from a preset.
    let isNew: Bool
    let service: any LocalMCPServing
    /// The second argument holds the values just typed, kept apart from the configuration.
    let onSave: (LocalMCPServerConfiguration, [String: String]) -> Void
    let onCancel: () -> Void

    @State private var name: String
    @State private var transport: LocalMCPTransport
    @State private var commandOrURL: String
    @State private var argumentsText: String
    @State private var isEnabled: Bool
    @State private var variables: [MCPEnvironmentVariable]
    @State private var storedNames: Set<String> = []

    init(
        initialServer: LocalMCPServerConfiguration?,
        isNew: Bool,
        service: any LocalMCPServing,
        onSave: @escaping (LocalMCPServerConfiguration, [String: String]) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.initialServer = initialServer
        self.isNew = isNew
        self.service = service
        self.onSave = onSave
        self.onCancel = onCancel
        _name = State(initialValue: initialServer?.name ?? "")
        #if os(macOS) && LOCALMLX_COMMAND_SERVERS
        _transport = State(initialValue: initialServer?.transport ?? .stdio)
        #else
        _transport = State(initialValue: .httpLocalhost)
        #endif
        _commandOrURL = State(initialValue: initialServer?.commandOrURL ?? "")
        _argumentsText = State(initialValue: LocalMCPArgumentText.join(initialServer?.arguments ?? []))
        _isEnabled = State(initialValue: initialServer?.isEnabled ?? false)
        _variables = State(
            initialValue: (initialServer?.environmentNames ?? []).map { MCPEnvironmentVariable(name: $0) }
        )
    }

    private var filledVariables: [MCPEnvironmentVariable] {
        guard transport == .stdio else { return [] }
        return variables.filter { !$0.trimmedName.isEmpty || !$0.trimmedValue.isEmpty }
    }

    private var environmentProblem: String? {
        do {
            try LocalMCPEnvironmentPolicy.validate(filledVariables.map(\.trimmedName))
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Server Configuration") {
                    TextField("Name", text: $name)
                    Picker("Transport", selection: $transport) {
                        #if os(macOS) && LOCALMLX_COMMAND_SERVERS
                        Text("Local stdio subprocess").tag(LocalMCPTransport.stdio)
                        #endif
                        Text("Localhost HTTP / SSE").tag(LocalMCPTransport.httpLocalhost)
                    }
                    TextField(
                        transport == .stdio ? "Executable (e.g. npx or uvx)" : "Loopback URL (http://127.0.0.1:3000/mcp)",
                        text: $commandOrURL
                    )
                    #if os(iOS)
                    .keyboardType(transport == .stdio ? .asciiCapable : .URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    #endif
                    if transport == .stdio {
                        TextField("Arguments (space-separated)", text: $argumentsText)
                        #if os(iOS)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        #endif
                        Text("Stdio launches are limited to npx and uvx. Every tool invocation requires your one-time approval.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Every tool invocation requires your one-time approval because server-declared effects are unverified.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Toggle("Enable immediately", isOn: $isEnabled)
                }
                if transport == .stdio {
                    MCPEnvironmentSection(
                        variables: $variables,
                        storedNames: storedNames,
                        problem: environmentProblem
                    )
                }
            }
            .formStyle(.grouped)
            .localizedNavigationTitle(isNew ? "Add MCP Server" : "Edit MCP Server")
            .task {
                if let initialServer, !isNew {
                    storedNames = await service.storedEnvironmentNames(for: initialServer)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let args = LocalMCPArgumentText.split(argumentsText)
                        var server = LocalMCPServerConfiguration(
                            id: initialServer?.id ?? UUID(),
                            name: name,
                            transport: transport,
                            commandOrURL: commandOrURL,
                            arguments: args,
                            isEnabled: isEnabled,
                            environmentNames: filledVariables.map(\.trimmedName)
                        )
                        // The permission only stands for the folder it was given for.
                        if server.folderPath == initialServer?.folderPath {
                            server.folderBookmark = initialServer?.folderBookmark
                        }
                        let values = filledVariables
                            .filter { !$0.trimmedValue.isEmpty }
                            .map { ($0.trimmedName, $0.trimmedValue) }
                        onSave(server, Dictionary(values) { _, last in last })
                    }
                    .disabled(
                        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || commandOrURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || environmentProblem != nil
                    )
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 420)
        #endif
    }
}
