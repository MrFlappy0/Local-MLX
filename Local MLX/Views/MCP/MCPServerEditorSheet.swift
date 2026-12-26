import SwiftUI

struct MCPServerEditorSheet: View {
    let initialServer: LocalMCPServerConfiguration?
    let onSave: (LocalMCPServerConfiguration) -> Void
    let onCancel: () -> Void

    @State private var name: String
    @State private var transport: LocalMCPTransport
    @State private var commandOrURL: String
    @State private var argumentsText: String
    @State private var isEnabled: Bool

    init(
        initialServer: LocalMCPServerConfiguration?,
        onSave: @escaping (LocalMCPServerConfiguration) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.initialServer = initialServer
        self.onSave = onSave
        self.onCancel = onCancel
        _name = State(initialValue: initialServer?.name ?? "")
        #if os(macOS)
        _transport = State(initialValue: initialServer?.transport ?? .stdio)
        #else
        _transport = State(initialValue: .httpLocalhost)
        #endif
        _commandOrURL = State(initialValue: initialServer?.commandOrURL ?? "")
        _argumentsText = State(initialValue: LocalMCPArgumentText.join(initialServer?.arguments ?? []))
        _isEnabled = State(initialValue: initialServer?.isEnabled ?? false)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Server Configuration") {
                    TextField("Name", text: $name)
                    Picker("Transport", selection: $transport) {
                        #if os(macOS)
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
            }
            .formStyle(.grouped)
            .localizedNavigationTitle(initialServer == nil ? "Add MCP Server" : "Edit MCP Server")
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
                            isEnabled: isEnabled
                        )
                        // The permission only stands for the folder it was given for.
                        if server.folderPath == initialServer?.folderPath {
                            server.folderBookmark = initialServer?.folderBookmark
                        }
                        onSave(server)
                    }
                    .disabled(
                        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || commandOrURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 300)
        #endif
    }
}
