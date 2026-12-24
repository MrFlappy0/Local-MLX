import SwiftUI

/// One-time approval request for a local MCP tool call.
struct ChatMCPApprovalCard: View {
    let approval: PendingMCPToolApproval
    let onAllow: () -> Void
    let onDecline: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "wrench.and.screwdriver.fill")
                    .foregroundStyle(.orange)
                Text("MCP Tool Approval Required")
                    .font(.caption.weight(.semibold))
                Spacer()
                Text(approval.server.name)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Text(LocalMCPClientService.displayTarget(for: approval.server))
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
            Text(approval.request.toolName)
                .font(.subheadline.weight(.medium))
            if !approval.descriptor.description.isEmpty {
                Text(approval.descriptor.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Server-provided descriptions and read-only claims are unverified. Review the full arguments before allowing this call once.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                Text("Arguments: \(approval.request.rawArgumentsJSON)")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(maxHeight: 160)
            HStack(spacing: 8) {
                Button("Allow Once") {
                    onAllow()
                }
                .buttonStyle(.borderedProminent)
                .tint(LocalMLXTheme.accent)
                .controlSize(.small)

                Button("Decline", role: .cancel) {
                    onDecline()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(12)
        .frame(maxWidth: ChatStyle.columnWidth, alignment: .leading)
        .background(Color.orange.opacity(0.06), in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.large, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.large, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.28), lineWidth: 1)
        }
        .padding(.horizontal, 16)
    }
}

/// Composer toggle for local MCP tools.
struct ChatMCPToolsButton: View {
    let viewModel: LocalChatViewModel

    var body: some View {
        Button {
            viewModel.isMCPToolsEnabled.toggle()
            if viewModel.isMCPToolsEnabled {
                Task { await viewModel.refreshMCPTools() }
            }
        } label: {
            Image(systemName: viewModel.isMCPToolsEnabled ? "checkmark.shield.fill" : "checkmark.shield")
                .foregroundStyle(viewModel.isMCPToolsEnabled ? LocalMLXTheme.accent : .primary)
                .frame(width: 34, height: 34)
                .background(
                    viewModel.isMCPToolsEnabled ? LocalMLXTheme.accentWash : LocalMLXTheme.subtleFill,
                    in: Circle()
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isAppleModelLoaded)
        .help("Local MCP tools. Every call asks for your approval.")
        .accessibilityLabel("Enable Local MCP Tools")
        .accessibilityValue(viewModel.isMCPToolsEnabled ? "On" : "Off")
    }
}
