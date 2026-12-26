import SwiftUI

enum MCPConnectionStatus: Equatable {
    case testing
    case connected(Int)
    case failed(String)
}

/// One configured MCP server with its test, enable, edit and remove controls.
struct MCPServerRow: View {
    let server: LocalMCPServerConfiguration
    let status: MCPConnectionStatus?
    let tools: [LocalMCPToolDescriptor]
    let onTest: () -> Void
    let onSetEnabled: (Bool) -> Void
    let onEdit: () -> Void
    let onRemove: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                MCPIcon(preset: LocalMCPServerPreset.matching(server))
                    .saturation(server.isEnabled ? 1 : 0)

                identity

                Spacer(minLength: 4)

                Menu {
                    actions
                } label: {
                    Label("Actions", systemImage: "ellipsis.circle")
                        .labelStyle(.iconOnly)
                        .localMLXTouchTarget()
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()

                Toggle("", isOn: Binding(get: { server.isEnabled }, set: { onSetEnabled($0) }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .accessibilityLabel(localizedString("Enable \(server.name)", locale: locale))
            }

            if case .failed(let message) = status {
                LocalMLXInlineNotice(
                    tone: .warning,
                    message: message,
                    actionTitle: "Retry",
                    onAction: onTest
                )
            }

            if !tools.isEmpty {
                discoveredTools
            }
        }
        .contextMenu { actions }
    }

    @ViewBuilder
    private var actions: some View {
        Button("Test Connection", systemImage: "bolt.horizontal", action: onTest)
            .disabled(status == .testing)
        Button("Edit…", systemImage: "pencil", action: onEdit)
        Divider()
        Button("Remove", systemImage: "trash", role: .destructive, action: onRemove)
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(server.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                statusBadge
            }
            Text(LocalMCPClientService.displayTarget(for: server))
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        switch status {
        case .testing:
            ProgressView().controlSize(.mini)
        case .connected(let count):
            Text("\(count) tools")
                .font(.caption2.weight(.medium))
                .foregroundStyle(LocalMLXTheme.successTint)
        case .failed:
            Text("Error")
                .font(.caption2.weight(.medium))
                .foregroundStyle(LocalMLXTheme.warningTint)
        case nil:
            EmptyView()
        }
    }

    private var discoveredTools: some View {
        DisclosureGroup("Discovered Tools (\(tools.count))") {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(tools) { tool in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(tool.name)
                                .font(.caption.monospaced().weight(.semibold))
                            Spacer()
                            Text(tool.requiresExplicitConfirmation ? "Approval Required" : "Read-Only")
                                .font(.caption2)
                                .foregroundStyle(tool.requiresExplicitConfirmation ? .orange : .secondary)
                        }
                        if !tool.description.isEmpty {
                            Text(tool.description)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        if let schema = tool.inputSchemaSummary {
                            Text(schema)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .font(.caption)
    }
}
