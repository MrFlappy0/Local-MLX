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

/// Equatable wrapper so the environment value does not invalidate on every shell update.
struct OpenMCPSettingsAction: Equatable {
    let perform: () -> Void

    static func == (lhs: Self, rhs: Self) -> Bool { true }
}

extension EnvironmentValues {
    /// Opens the MCP settings page; set by the app shell.
    @Entry var openMCPSettings: OpenMCPSettingsAction? = nil
    /// True while settings are on screen, so the composer rereads the server list afterwards.
    @Entry var isSettingsAreaPresented = false
}

/// Composer toggle for local MCP tools. Offers setup when no server is enabled.
struct ChatMCPToolsButton: View {
    let viewModel: LocalChatViewModel

    @Environment(\.openMCPSettings) private var openSettings
    @Environment(\.isSettingsAreaPresented) private var isSettingsPresented
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var hasEnabledServer: Bool?
    @State private var explainsUnavailability = false

    private var needsConfiguration: Bool {
        hasEnabledServer == false && openSettings != nil
    }

    /// With no server to use, iPhone leaves the room to the model name; setup stays in Settings.
    private var isHidden: Bool {
        horizontalSizeClass == .compact && hasEnabledServer != true && !viewModel.isMCPToolsEnabled
    }

    var body: some View {
        Group {
            if !isHidden {
                button
            }
        }
        .task(id: isSettingsPresented) { await reloadServers() }
    }

    private var button: some View {
        Button {
            if viewModel.isAppleModelLoaded {
                explainsUnavailability = true
            } else {
                Task { await activate() }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: viewModel.isMCPToolsEnabled ? "wrench.and.screwdriver.fill" : "wrench.and.screwdriver")
                // Icon only on iPhone: the composer row has no room for the word.
                if needsConfiguration, horizontalSizeClass != .compact {
                    Text("Configure")
                } else if viewModel.isMCPToolsEnabled {
                    Text(viewModel.availableMCPTools.count, format: .number)
                        .monospacedDigit()
                }
            }
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(viewModel.isMCPToolsEnabled ? LocalMLXTheme.accent : .secondary)
            .opacity(viewModel.isAppleModelLoaded ? 0.5 : 1)
            .padding(.horizontal, 8)
            .frame(minWidth: 34, minHeight: 34)
            .background(
                viewModel.isMCPToolsEnabled ? LocalMLXTheme.accentWash : .clear,
                in: Capsule()
            )
            .contentShape(Capsule())
            .localMLXTouchTarget()
        }
        .buttonStyle(.plain)
        .popover(isPresented: $explainsUnavailability) {
            Text("Tools work with downloaded models. The built-in Apple model cannot call them.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 240)
                .padding(LocalMLXTheme.Spacing.lg)
                .presentationCompactAdaptation(.popover)
        }
        .help("Local MCP tools. Every call asks for your approval.")
        .accessibilityLabel(needsConfiguration ? "Configure MCP Servers" : "Enable Local MCP Tools")
        .accessibilityValue(accessibilityValue)
    }

    private var accessibilityValue: Text {
        if needsConfiguration {
            Text(verbatim: "")
        } else if viewModel.isMCPToolsEnabled {
            Text("\(viewModel.availableMCPTools.count) tools")
        } else {
            Text("Off")
        }
    }

    /// Reads the saved configuration only; no server is contacted until tools are enabled.
    private func reloadServers() async {
        guard let servers = try? await viewModel.mcpClient.servers() else { return }
        hasEnabledServer = servers.contains(where: \.isEnabled)
    }

    private func activate() async {
        await reloadServers()
        if needsConfiguration {
            viewModel.isMCPToolsEnabled = false
            openSettings?.perform()
            return
        }
        viewModel.isMCPToolsEnabled.toggle()
        if viewModel.isMCPToolsEnabled {
            await viewModel.refreshMCPTools()
            // Said where the tools were turned on: the details are otherwise out of sight.
            if viewModel.isMCPToolsEnabled, !viewModel.unansweredMCPServers.isEmpty {
                viewModel.errorMessage = localizedString(
                    "Not answering: \(viewModel.unansweredMCPServers.joined(separator: "\n"))"
                )
            }
        }
    }
}
