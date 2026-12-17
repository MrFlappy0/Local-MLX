#if os(macOS)
import AppKit
import SwiftUI

struct MenuBarPopoverView: View {
    let coordinator: AppCoordinator

    @Environment(\.openWindow) private var openWindow
    @Environment(\.locale) private var locale
    @State private var quickPrompt = ""

    private var chat: LocalChatViewModel { coordinator.chatViewModel }
    private var library: LocalModelLibrary { coordinator.modelLibrary }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerSection

            if chat.gpuMemorySnapshot != nil || chat.liveTokensPerSecond != nil {
                Divider()
                memoryAndSpeedSection
            }

            if library.selectedModel != nil {
                Divider()
                quickAskSection
            }

            Divider()

            actionsSection
        }
        .padding(14)
        .frame(minWidth: 320, idealWidth: 340, maxWidth: 380)
        .task {
            await chat.refreshMemorySnapshot()
        }
    }

    private var headerSection: some View {
        HStack(spacing: 10) {
            Image(systemName: "cpu.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(LocalMLXTheme.accent)
                .frame(width: 34, height: 34)
                .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(LocalMLXTheme.accentOutline, lineWidth: 1)
                }

            VStack(alignment: .leading, spacing: 2) {
                Text("Local MLX")
                    .font(.headline)
                Group {
                    if let selectedModel = library.selectedModel {
                        Text(selectedModel.name)
                    } else {
                        Text("No model selected")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            }

            Spacer(minLength: 4)

            statusBadge
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if chat.isLoadingModel {
            LocalMLXStatusPill(title: "Loading", symbol: "hourglass", tint: .orange)
        } else if chat.isGenerating {
            LocalMLXStatusPill(title: "Active", symbol: "waveform", tint: LocalMLXTheme.accent)
        } else if chat.loadedModelID != nil {
            LocalMLXStatusPill(title: "Ready", symbol: "checkmark.circle.fill", tint: LocalMLXTheme.accent)
        } else {
            LocalMLXStatusPill(title: "Idle", symbol: "moon.zzz", tint: .secondary)
        }
    }

    private var memoryAndSpeedSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let snapshot = chat.gpuMemorySnapshot {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Label("GPU Memory", systemImage: "memorychip")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(ByteCountFormatter.string(fromByteCount: Int64(snapshot.activeBytes), countStyle: .memory))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.primary)
                    }

                    if let ratio = snapshot.utilizationRatio, let maxBytes = snapshot.recommendedMaxBytes {
                        ProgressView(value: ratio)
                            .progressViewStyle(.linear)
                            .tint(ratio > 0.85 ? .orange : LocalMLXTheme.accent)
                        HStack {
                            Text("Recommended limit")
                            Spacer()
                            Text(ByteCountFormatter.string(fromByteCount: Int64(maxBytes), countStyle: .memory))
                                .monospacedDigit()
                        }
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    }
                }
            }

            if let tps = chat.liveTokensPerSecond {
                HStack {
                    Label("Throughput", systemImage: "bolt.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    let formatted = tps.formatted(.number.precision(.fractionLength(1)).locale(locale))
                    Text("\(formatted) tok/s")
                        .font(.caption.monospacedDigit())
                }
            }
        }
        .padding(10)
        .localMLXSurface(cornerRadius: 12)
    }

    private var quickAskSection: some View {
        HStack(spacing: 6) {
            TextField("Quick prompt…", text: $quickPrompt)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    submitQuickPrompt()
                }
                .disabled(chat.isGenerating || chat.isLoadingModel)

            Button {
                submitQuickPrompt()
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .foregroundStyle(LocalMLXTheme.accent)
            .disabled(
                chat.isGenerating
                    || chat.isLoadingModel
                    || quickPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            )
            .help("Open Local MLX and send this prompt")
            .accessibilityLabel("Send Message")
        }
    }

    private var actionsSection: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    openMainWindow()
                } label: {
                    Label("Open Window", systemImage: "macwindow")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(LocalMLXTheme.accent)
                .controlSize(.small)

                Button {
                    openMainWindow()
                    Task { await coordinator.startNewConversation() }
                } label: {
                    Label("New Chat", systemImage: "square.and.pencil")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(chat.isLoadingModel || chat.isResettingConversation)
            }

            HStack(spacing: 8) {
                if chat.isGenerating {
                    Button {
                        Task { await chat.stopGeneration() }
                    } label: {
                        Label("Stop Generation", systemImage: "stop.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                    .controlSize(.small)
                } else if chat.loadedModelID != nil {
                    Button {
                        Task { _ = await chat.unloadModel() }
                    } label: {
                        Label("Unload Model", systemImage: "eject")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.borderless)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }

    private func submitQuickPrompt() {
        let prompt = quickPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }
        quickPrompt = ""
        openMainWindow()
        Task {
            await coordinator.sendQuickPromptFromMenuBar(prompt)
        }
    }

    private func openMainWindow() {
        NSApplication.shared.activate(ignoringOtherApps: true)
        if let window = NSApplication.shared.windows.first(where: {
            $0.canBecomeMain && !($0.identifier?.rawValue.localizedCaseInsensitiveContains("settings") ?? false)
        }) {
            window.makeKeyAndOrderFront(nil)
        } else {
            openWindow(id: "main")
        }
    }
}
#endif
