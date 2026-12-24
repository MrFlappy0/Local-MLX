import SwiftUI

struct LocalAPIServerSettingsView: View {
    @Bindable var server: LocalAPIServer
    var isEmbeddedInSettings: Bool = false

    @Environment(\.locale) private var locale
    @State private var copiedMessage: String?
    @State private var selectedPreset: LocalAPIIntegrationPreset = .continueDev

    var body: some View {
        let scrollContent = ScrollView {
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.lg) {
                LocalMLXPageHeader(
                    "Local API",
                    subtitle: "Connect local editors, scripts, and CLI tools to the model loaded in Local MLX over 127.0.0.1.",
                    statusTitle: server.isRunning ? "Running" : "Stopped",
                    statusSymbol: server.isRunning ? "checkmark.circle.fill" : "pause.circle",
                    statusTint: server.isRunning ? LocalMLXTheme.successTint : .secondary
                )

                connectionCard
                securityCard
                presetsCard
                routesCard
            }
            .frame(maxWidth: LocalMLXTheme.contentWidth, alignment: .leading)
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollIndicators(.hidden)
        .background(LocalMLXTheme.canvasBackground)
        .tint(LocalMLXTheme.accent)

        Group {
            if isEmbeddedInSettings {
                scrollContent
            } else {
                scrollContent
                    .localizedNavigationTitle("Local API")
            }
        }
        .onChange(of: server.isRunning) { _, _ in
            copiedMessage = nil
        }
        .onDisappear {
            copiedMessage = nil
        }
    }

    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            LocalMLXSectionHeader(
                server.isRunning ? "Server running on this device" : "Server is off",
                subtitle: "Accepts requests through 127.0.0.1 only, serialized one completion at a time (up to 30 requests/min, 5 min max per turn)."
            )

            if let model = server.currentModel {
                LabeledContent("Loaded model", value: model.name)
                    .font(.subheadline)
            } else {
                LocalMLXInlineNotice(
                    tone: .warning,
                    message: localizedString("Load a model in Chat before starting the local API server.", locale: locale)
                )
            }

            serverControls

            if let error = server.lastError {
                LocalMLXInlineNotice(
                    tone: .error,
                    title: "Local API Error",
                    message: error
                )
            }

            if let copiedMessage {
                LocalMLXInlineNotice(
                    tone: .success,
                    message: copiedMessage,
                    onDismiss: { self.copiedMessage = nil }
                )
            }
        }
        .padding(16)
        .localMLXSurface(cornerRadius: LocalMLXTheme.cardCornerRadius)
    }

    private var securityCard: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            LocalMLXSectionHeader(
                "Connection & Authentication",
                subtitle: "Every request requires a Bearer token on loopback HTTP."
            )

            Toggle(isOn: $server.useStaticToken) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Use persistent static token")
                        .font(.subheadline.weight(.medium))
                    Text("Keep the same bearer token across restarts for IDE integrations (saved in Keychain).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .disabled(server.isRunning)

            if server.useStaticToken && !server.staticToken.isEmpty && !server.isRunning {
                credentialRow(
                    title: "Static token",
                    value: server.staticToken,
                    copyLabel: "Copy Token"
                )
            }

            if server.useStaticToken {
                Button("Regenerate Static Token", systemImage: "arrow.clockwise") {
                    server.regenerateStaticToken()
                    copiedMessage = localizedString("Static token regenerated.", locale: locale)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if server.isRunning, let token = server.accessToken {
                VStack(alignment: .leading, spacing: 14) {
                    credentialRow(
                        title: "Base URL",
                        value: server.baseURL,
                        copyLabel: "Copy URL"
                    )
                    credentialRow(
                        title: server.useStaticToken ? "Static token" : "Session token",
                        value: token,
                        copyLabel: "Copy Token"
                    )
                }

                if !server.useStaticToken {
                    Text("The token is temporary and rotates each time you start the server.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else if !server.useStaticToken {
                Text("Start the server above to generate a base URL and a temporary session token.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .localMLXSurface(cornerRadius: LocalMLXTheme.cardCornerRadius)
    }

    private var presetsCard: some View {
        let modelID = server.currentModel?.id ?? "local-mlx-model"
        let token = server.accessToken ?? (server.useStaticToken ? server.staticToken : "")
        let snippet = selectedPreset.configurationSnippet(
            baseURL: server.baseURL,
            modelID: modelID,
            token: token
        )

        return VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            LocalMLXSectionHeader("Quick Integration Presets") {
                Button {
                    LocalMLXClipboard.copy(snippet)
                    copiedMessage = localizedString("Copied \(selectedPreset.displayName) snippet.", locale: locale)
                } label: {
                    Label("Copy Snippet", systemImage: "doc.on.doc")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            LocalMLXFlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(LocalAPIIntegrationPreset.allCases) { preset in
                    LocalMLXFilterChip(
                        verbatim: preset.displayName,
                        symbol: preset.symbol,
                        isSelected: selectedPreset == preset
                    ) {
                        selectedPreset = preset
                    }
                }
            }

            ScrollView(.horizontal) {
                Text(snippet)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(
                LocalMLXTheme.subtleFill,
                in: RoundedRectangle(cornerRadius: LocalMLXTheme.compactCornerRadius, style: .continuous)
            )
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .localMLXSurface(cornerRadius: LocalMLXTheme.cardCornerRadius)
    }

    private var serverControls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                portStepper
                    .frame(maxWidth: 320, alignment: .leading)
                Spacer(minLength: 0)
                startStopButton
            }

            VStack(alignment: .leading, spacing: 12) {
                portStepper
                startStopButton
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var portStepper: some View {
        Stepper(value: $server.port, in: 1...65_535) {
            LabeledContent("Local port") {
                TextField(
                    "Port",
                    value: Binding(
                        get: { server.port },
                        set: { server.port = min(max($0, 1), 65_535) }
                    ),
                    format: .number.grouping(.never)
                )
                .textFieldStyle(.roundedBorder)
                .monospacedDigit()
                .frame(minWidth: 82)
                .fixedSize(horizontal: true, vertical: false)
                .multilineTextAlignment(.trailing)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
                .accessibilityLabel("Local port")
            }
        }
        .disabled(server.isRunning)
    }

    private var startStopButton: some View {
        Button {
            if server.isRunning {
                server.stop()
            } else {
                server.start()
            }
        } label: {
            Label(
                server.isRunning ? "Stop Server" : "Start Server",
                systemImage: server.isRunning ? "stop.fill" : "play.fill"
            )
        }
        .buttonStyle(.borderedProminent)
        .tint(server.isRunning ? .secondary : LocalMLXTheme.accent)
        .disabled(!server.isRunning && (!server.isConfigured || server.currentModel == nil))
        .help(server.isRunning ? "Stop the local API server" : "Start the local API server")
    }

    private var routesCard: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            LocalMLXSectionHeader("Supported Routes")
            Text("GET /v1/health, GET /v1/models, and POST /v1/chat/completions. Text messages and streaming responses use the model already loaded in Local MLX.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .localMLXSurface(cornerRadius: LocalMLXTheme.cardCornerRadius)
    }

    private func credentialRow(title: LocalizedStringKey, value: String, copyLabel: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            HStack(spacing: 12) {
                Text(value)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                copyButton(value: value, label: copyLabel)
            }
            .padding(12)
            .background(
                LocalMLXTheme.subtleFill,
                in: RoundedRectangle(cornerRadius: LocalMLXTheme.compactCornerRadius, style: .continuous)
            )
        }
    }

    private func copyButton(value: String, label: LocalizedStringKey) -> some View {
        Button(label) {
            LocalMLXClipboard.copy(value)
            copiedMessage = localizedString("Copied to the clipboard.", locale: locale)
        }
        .buttonStyle(.bordered)
    }
}
