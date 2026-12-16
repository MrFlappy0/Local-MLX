import SwiftUI

#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

struct LocalAPIServerSettingsView: View {
    @Bindable var server: LocalAPIServer

    @Environment(\.locale) private var locale
    @State private var copiedMessage: String?
    @State private var selectedPreset: LocalAPIIntegrationPreset = .continueDev

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                pageHeading
                    .padding(.bottom, 14)
                connectionCard
                securityCard
                presetsCard
                routesCard
            }
            .frame(maxWidth: LocalMLXTheme.contentWidth, alignment: .leading)
            .padding(.horizontal, 28)
            .padding(.vertical, 30)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollIndicators(.hidden)
        .background(LocalMLXTheme.canvasBackground)
        .navigationTitle("Local API")
        .tint(LocalMLXTheme.accent)
        .onChange(of: server.isRunning) { _, _ in
            copiedMessage = nil
        }
        .onDisappear {
            copiedMessage = nil
        }
    }

    private var pageHeading: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "network")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(LocalMLXTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text("Local API")
                        .font(.largeTitle.weight(.bold))
                    Text("Connect coding tools and scripts to the model loaded in Local MLX.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.bottom, 2)
    }

    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: server.isRunning ? "checkmark.circle.fill" : "lock.shield")
                    .font(.title2)
                    .foregroundStyle(server.isRunning ? LocalMLXTheme.accent : Color.secondary)
                    .frame(width: 42, height: 42)
                    .background(LocalMLXTheme.surface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 5) {
                    Text(server.isRunning ? "Server running on this device" : "Server is off")
                        .font(.headline)
                    Text("Requests are accepted through 127.0.0.1 only. The server stops when you turn it off or quit the app.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("The server handles one generation at a time, allows up to 30 requests per minute, and ends a generation after five minutes.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)
            }

            Rectangle()
                .fill(LocalMLXTheme.outline)
                .frame(height: 1)

            if let model = server.currentModel {
                LabeledContent("Loaded model", value: model.name)
                    .font(.subheadline)
            } else {
                Label("Load a model in Chat before starting the server.", systemImage: "cpu")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
            }

            serverControls

            if let error = server.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            }

            if let copiedMessage {
                Label(copiedMessage, systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(LocalMLXTheme.accent)
            }
        }
        .padding(.vertical, 18)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.outline.frame(height: 1)
        }
    }

    private var securityCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Connection details", systemImage: "key.horizontal")
                .font(.headline)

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
                    Text("The token is temporary and changes each time you start the server.")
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
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.outline.frame(height: 1)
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

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Quick Integration Presets", systemImage: "wrench.and.screwdriver")
                    .font(.headline)
                Spacer()
                Button {
                    LocalMLXClipboard.copy(snippet)
                    copiedMessage = localizedString("Copied \(selectedPreset.displayName) snippet.", locale: locale)
                } label: {
                    Label("Copy Snippet", systemImage: "doc.on.doc")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(LocalAPIIntegrationPreset.allCases) { preset in
                        let isSelected = selectedPreset == preset
                        Button {
                            selectedPreset = preset
                        } label: {
                            Label(preset.displayName, systemImage: preset.symbol)
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    isSelected ? LocalMLXTheme.accentWash : LocalMLXTheme.subtleFill,
                                    in: Capsule()
                                )
                                .overlay {
                                    Capsule().strokeBorder(
                                        isSelected ? LocalMLXTheme.accentOutline : LocalMLXTheme.outline,
                                        lineWidth: 1
                                    )
                                }
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(isSelected ? LocalMLXTheme.accent : .primary)
                    }
                }
            }
            .scrollIndicators(.hidden)

            Text(snippet)
                .font(.caption.monospaced())
                .textSelection(.enabled)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LocalMLXTheme.subtleFill, in: RoundedRectangle(cornerRadius: LocalMLXTheme.compactCornerRadius, style: .continuous))
        }
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.outline.frame(height: 1)
        }
    }

    private var serverControls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                portStepper
                    .frame(maxWidth: 300, alignment: .leading)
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
                Text("\(server.port)")
                    .monospacedDigit()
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
        VStack(alignment: .leading, spacing: 10) {
            Label("Supported routes", systemImage: "point.3.connected.trianglepath.dotted")
                .font(.headline)
            Text("GET /v1/health, GET /v1/models, and POST /v1/chat/completions. Text messages and streaming responses use the model already loaded in Local MLX.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.outline.frame(height: 1)
        }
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
            .background(LocalMLXTheme.subtleFill, in: RoundedRectangle(cornerRadius: LocalMLXTheme.compactCornerRadius, style: .continuous))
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
