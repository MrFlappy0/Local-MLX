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
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    identity
                    Spacer()
                    controls
                }
                VStack(alignment: .leading, spacing: 8) {
                    identity
                    HStack {
                        Spacer()
                        controls
                    }
                }
            }

            HStack(spacing: LocalMLXTheme.Spacing.lg) {
                Button(action: onEdit) {
                    textActionLabel("Edit")
                }
                .foregroundStyle(LocalMLXTheme.accent)

                Button(role: .destructive, action: onRemove) {
                    textActionLabel("Remove")
                }
                .foregroundStyle(LocalMLXTheme.dangerTint)
            }
            .font(.caption)
            .buttonStyle(.plain)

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
        .padding(.vertical, 4)
    }

    private func textActionLabel(_ title: LocalizedStringKey) -> some View {
        Text(title)
            #if os(iOS)
            .frame(minWidth: 44, minHeight: 44)
            #endif
            .contentShape(Rectangle())
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: 3) {
            LocalMLXFlowLayout(spacing: 6, lineSpacing: 4) {
                Text(server.name)
                    .font(.subheadline.weight(.medium))
                Text(server.transport == .stdio ? "stdio" : "HTTP")
                    .font(.caption2.monospaced())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(LocalMLXTheme.subtleFill, in: Capsule())
                statusBadge
            }
            Text(LocalMCPClientService.displayTarget(for: server))
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            Button("Test", action: onTest)
                .buttonStyle(.bordered)
                #if os(macOS)
                .controlSize(.small)
                #endif
                .disabled(status == .testing)

            Toggle("", isOn: Binding(get: { server.isEnabled }, set: { onSetEnabled($0) }))
                .labelsHidden()
                .toggleStyle(.switch)
                #if os(macOS)
                .controlSize(.small)
                #endif
                .accessibilityLabel(localizedString("Enable \(server.name)", locale: locale))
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
