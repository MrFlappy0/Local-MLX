import SwiftUI

struct LocalAPIServerSettingsView: View {
    @Bindable var server: LocalAPIServer
    var isEmbeddedInSettings: Bool = false

    @Environment(\.locale) private var locale
    @State private var copiedMessage: String?
    @State private var selectedPreset: LocalAPIIntegrationPreset = .continueDev

    var body: some View {
        let form = SettingsForm {
            Section {
                SettingsPageHeader(.localAPI, detail: "Use the loaded model from your editor, scripts and command-line tools on this device.")
            }

            connectionCard
            securityCard
            presetsCard
            routesCard
        }

        Group {
            if isEmbeddedInSettings {
                form
            } else {
                form
                    .readableScrollWidth()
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
        Section {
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
    }

    private var securityCard: some View {
        Section {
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
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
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

                if !server.useStaticToken {
                    Text("The token is temporary and rotates each time you start the server.")
                        .font(.caption)
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                }
            } else if !server.useStaticToken {
                Text("Start the server above to generate a base URL and a temporary session token.")
                    .font(.callout)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var presetsCard: some View {
        let modelID = server.currentModel?.id ?? "local-mlx-model"
        let token = server.accessToken ?? (server.useStaticToken ? server.staticToken : "")
        let snippet = selectedPreset.configurationSnippet(
            baseURL: server.baseURL,
            modelID: modelID,
            token: token
        )

        return Section {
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
                    .padding(LocalMLXTheme.Spacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(
                LocalMLXTheme.Surface.well,
                in: RoundedRectangle(cornerRadius: LocalMLXTheme.compactCornerRadius, style: .continuous)
            )
        }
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
        HStack(spacing: 8) {
            Text("Local port")
            TextField(
                "Port",
                value: Binding(
                    get: { server.port },
                    set: { server.port = min(max($0, 1), 65_535) }
                ),
                format: .number.grouping(.never)
            )
            .labelsHidden()
            .textFieldStyle(.roundedBorder)
            .monospacedDigit()
            .frame(minWidth: 82)
            .fixedSize(horizontal: true, vertical: false)
            .multilineTextAlignment(.trailing)
            #if os(iOS)
            .keyboardType(.numberPad)
            #endif
            .accessibilityLabel("Local port")
            Stepper("Local port", value: $server.port, in: 1...65_535)
                .labelsHidden()
        }
        .disabled(server.isRunning)
    }

    @ViewBuilder
    private var startStopButton: some View {
        let button = Button {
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
        .disabled(!server.isRunning && (!server.isConfigured || server.currentModel == nil))
        .help(server.isRunning ? "Stop the local API server" : "Start the local API server")

        if server.isRunning {
            button.buttonStyle(.bordered)
        } else {
            button.localMLXProminentButton()
        }
    }

    private var routesCard: some View {
        Section {
            LocalMLXSectionHeader("Supported Routes")
            Text("GET /v1/health, GET /v1/models, and POST /v1/chat/completions. Text messages and streaming responses use the model already loaded in Local MLX.")
                .font(.callout)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func credentialRow(title: LocalizedStringKey, value: String, copyLabel: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            HStack(spacing: LocalMLXTheme.Spacing.md) {
                Text(value)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                copyButton(value: value, label: copyLabel)
            }
            .padding(LocalMLXTheme.Spacing.md)
            .background(
                LocalMLXTheme.Surface.well,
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
