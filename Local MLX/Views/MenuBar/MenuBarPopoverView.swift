#if os(macOS)
import AppKit
import SwiftUI

/// The menu bar window: ask, follow the current reply, and get back to recent work.
struct MenuBarPopoverView: View {
    let coordinator: AppCoordinator

    @Environment(\.openWindow) private var openWindow
    @Environment(\.locale) private var locale
    @State private var quickPrompt = ""
    private let appLock = AppLock.shared

    private var chat: LocalChatViewModel { coordinator.chatViewModel }
    private var library: LocalModelLibrary { coordinator.modelLibrary }
    private var isBusy: Bool { chat.isGenerating || chat.isLoadingModel }

    var body: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            if appLock.isLocked {
                lockedContent
            } else {
                unlockedContent
            }
        }
        .padding(LocalMLXTheme.Spacing.md)
        .frame(width: 350)
        .task {
            await chat.refreshMemorySnapshot()
            await chat.refreshRecentConversations()
        }
    }

    @ViewBuilder
    private var unlockedContent: some View {
        MenuBarHeader(coordinator: coordinator)

        if library.selectedModel != nil {
            quickAsk
        } else {
            Button("Choose a Model…") {
                coordinator.selectedSection = .models
                openMainWindow()
            }
            .buttonStyle(.borderedProminent)
            .frame(maxWidth: .infinity)
        }

        // With the app lock on, the menu bar shows no chat content.
        if !appLock.isEnabled {
            MenuBarReplyCard(chat: chat)
            MenuBarRecentList(chat: chat) { conversation in
                coordinator.openConversation(conversation)
                openMainWindow()
            }
        }
        MenuBarSystemCard(coordinator: coordinator)

        Divider()
        footer
    }

    @ViewBuilder
    private var lockedContent: some View {
        Label("Local MLX is locked", systemImage: "lock.fill")
            .font(.headline)

        HStack {
            Button("Unlock") {
                let reason = localizedString("Unlock Local MLX", locale: locale)
                openMainWindow()
                Task { await appLock.unlock(reason: reason) }
            }
            .buttonStyle(.borderedProminent)
            .disabled(appLock.isAuthenticating)

            Spacer()

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
        }
    }

    private var quickAsk: some View {
        HStack(spacing: 6) {
            TextField("Quick prompt…", text: $quickPrompt, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...4)
                .onSubmit(submitQuickPrompt)
                .disabled(isBusy)

            if chat.isGenerating {
                Button {
                    Task { await chat.stopGeneration() }
                } label: {
                    Image(systemName: "stop.circle.fill").font(.title2)
                }
                .help("Stop Generation")
                .accessibilityLabel("Stop Generation")
            } else {
                Button(action: submitQuickPrompt) {
                    Image(systemName: "arrow.up.circle.fill").font(.title2)
                }
                .disabled(isBusy || quickPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help("Open Local MLX and send this prompt")
                .accessibilityLabel("Send Quick Prompt")
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(LocalMLXTheme.accent)
        .padding(.leading, 12)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.medium)
    }

    private var footer: some View {
        HStack(spacing: LocalMLXTheme.Spacing.md) {
            Button {
                openMainWindow()
                Task { await coordinator.startNewConversation() }
            } label: {
                Label("New Chat", systemImage: "square.and.pencil")
            }
            .disabled(chat.isLoadingModel || chat.isResettingConversation)

            Button {
                openMainWindow()
            } label: {
                Label("Open Window", systemImage: "macwindow")
            }

            Spacer()

            SettingsLink {
                Image(systemName: "gearshape")
            }
            .simultaneousGesture(TapGesture().onEnded { NSApp.activate() })
            .help("Settings")
            .accessibilityLabel("Settings")

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "power")
            }
            .help("Quit")
            .accessibilityLabel("Quit")
        }
        .buttonStyle(.plain)
        .font(.callout)
        .foregroundStyle(.secondary)
    }

    private func submitQuickPrompt() {
        let prompt = quickPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, !isBusy else { return }
        quickPrompt = ""
        openMainWindow()
        Task {
            await coordinator.sendQuickPromptFromMenuBar(prompt)
        }
    }

    private func openMainWindow() {
        if !MainWindowPresenter.bringToFront() {
            openWindow(id: "main")
        }
    }
}

/// The status item itself: its symbol says whether a model is working.
struct MenuBarStatusIcon: View {
    let chat: LocalChatViewModel

    var body: some View {
        Image(systemName: symbol)
            .accessibilityLabel("Local MLX")
    }

    private var symbol: String {
        if chat.isLoadingModel { return "hourglass" }
        if chat.isGenerating { return "waveform" }
        return chat.loadedModelID == nil ? "cpu" : "cpu.fill"
    }
}
#endif
