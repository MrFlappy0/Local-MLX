import SwiftUI

/// What to run in Terminal for a catalog server, and where it comes from.
struct MCPSetupGuide: View {
    let preset: LocalMCPServerPreset

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if preset.connectionConfiguration.transport == .stdio {
                command(preset.launchSummary)
            } else if let terminalCommand = preset.terminalCommand {
                Text("Run this in Terminal, then test the connection:")
                command(terminalCommand)
                Button("Copy Command", systemImage: "doc.on.doc") { LocalMLXClipboard.copy(terminalCommand) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Text("While it runs, it asks for no password: other apps on this Mac can use it. Press Control-C to stop it.")
                    .foregroundStyle(.secondary)
            }
            if let source = preset.sourceURL {
                Link(destination: source) {
                    Label("Source and Documentation", systemImage: "arrow.up.right.square")
                }
            }
        }
    }

    private func command(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.caption.monospaced())
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }
}

#Preview("MCP Setup Guide") {
    MCPSetupGuide(preset: .postgresReadOnly)
        .padding()
        .frame(width: 320)
}
