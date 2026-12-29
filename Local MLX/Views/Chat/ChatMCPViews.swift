import SwiftUI

/// One-time approval request for a local MCP tool call.
struct ChatMCPApprovalCard: View {
    let approval: PendingMCPToolApproval
    let onAllow: () -> Void
    let onDecline: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            HStack(spacing: LocalMLXTheme.Spacing.sm) {
                Image(systemName: "wrench.and.screwdriver.fill")
                    .foregroundStyle(LocalMLXTheme.warningTint)
                    .accessibilityHidden(true)
                Text("MCP Tool Approval Required")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
            }
            Text(approval.request.toolName)
                .font(.headline)
                .foregroundStyle(LocalMLXTheme.Ink.primary)
            VStack(alignment: .leading, spacing: 2) {
                Text(approval.server.name)
                    .font(.caption.weight(.medium))
                Text(LocalMCPClientService.displayTarget(for: approval.server))
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
            }
            .foregroundStyle(LocalMLXTheme.Ink.secondary)
            if !approval.descriptor.description.isEmpty {
                Text(approval.descriptor.description)
                    .font(.caption)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Server-provided descriptions and read-only claims are unverified. Review the full arguments before allowing this call once.")
                .font(.caption)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                Text("Arguments: \(approval.request.rawArgumentsJSON)")
                    .font(.caption.monospaced())
                    .foregroundStyle(LocalMLXTheme.Ink.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(LocalMLXTheme.Spacing.sm)
            }
            .frame(maxHeight: 160)
            .background(
                LocalMLXTheme.Surface.well,
                in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous)
            )
            HStack(spacing: LocalMLXTheme.Spacing.sm) {
                Button("Allow Once") {
                    onAllow()
                }
                .localMLXProminentButton()

                Button("Decline", role: .cancel) {
                    onDecline()
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(LocalMLXTheme.Spacing.lg)
        .frame(maxWidth: ChatStyle.columnWidth, alignment: .leading)
        .background(
            LocalMLXTheme.Surface.card,
            in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous)
                .strokeBorder(LocalMLXTheme.hairline, lineWidth: 1)
        }
        .padding(.horizontal, LocalMLXTheme.Spacing.lg)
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
        // Icon only on iPhone: the composer row has no room for the word.
        let isEnabled = viewModel.isMCPToolsEnabled
        let showsText = horizontalSizeClass != .compact && (needsConfiguration || isEnabled)
        let symbol = isEnabled ? "wrench.and.screwdriver.fill" : "wrench.and.screwdriver"
        return HStack(spacing: 0) {
            if showsText {
                Button(action: toggle) {
                    Label {
                        if needsConfiguration {
                            Text("Configure")
                        } else {
                            Text(viewModel.availableMCPTools.count, format: .number)
                                .monospacedDigit()
                        }
                    } icon: {
                        Image(systemName: symbol)
                    }
                    .lineLimit(1)
                }
                .buttonStyle(.gaugeChip(isActive: isEnabled))
            } else {
                Button(action: toggle) {
                    Label("Enable Local MCP Tools", systemImage: symbol)
                        .font(.body.weight(.medium))
                }
                .buttonStyle(.gaugeIcon(isActive: isEnabled))
            }
        }
        .fixedSize()
        .opacity(viewModel.isAppleModelLoaded ? 0.5 : 1)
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

    private func toggle() {
        if viewModel.isAppleModelLoaded {
            explainsUnavailability = true
        } else {
            Task { await activate() }
        }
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

private extension PendingMCPToolApproval {
    static var sample: Self {
        let server = LocalMCPServerConfiguration(name: "Files", transport: .stdio, commandOrURL: "/usr/local/bin/files-server")
        return Self(
            conversationID: UUID(),
            assistantMessageID: UUID(),
            originalUserPrompt: "List my notes",
            request: LocalMCPToolCallRequest(toolName: "list_files", rawArgumentsJSON: #"{"path": "Notes"}"#, argumentsData: Data()),
            server: server,
            descriptor: LocalMCPToolDescriptor(
                serverID: server.id,
                serverName: server.name,
                name: "list_files",
                description: "Lists the files of a folder.",
                requiresExplicitConfirmation: true
            )
        )
    }
}

#Preview("Approval") {
    ChatMCPApprovalCard(approval: .sample, onAllow: {}, onDecline: {})
        .padding(.vertical)
}

#Preview("Approval, dark") {
    ChatMCPApprovalCard(approval: .sample, onAllow: {}, onDecline: {})
        .padding(.vertical)
        .preferredColorScheme(.dark)
}
