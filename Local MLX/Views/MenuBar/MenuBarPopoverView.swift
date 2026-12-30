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
            // A menu bar window does not always report an active scene, so measure once here.
            await chat.refreshMemorySnapshot()
            await chat.refreshRecentConversations()
        }
        .liveMemory(of: chat)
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
            .localMLXProminentButton()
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
        MenuBarFooter(
            isNewChatDisabled: chat.isLoadingModel || chat.isResettingConversation,
            onNewChat: {
                openMainWindow()
                Task { await coordinator.startNewConversation() }
            },
            onOpenWindow: openMainWindow
        )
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
            .localMLXProminentButton()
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
                        .frame(minWidth: LocalMLXTheme.Metrics.iconButton, minHeight: LocalMLXTheme.Metrics.iconButton)
                }
                .help("Stop Generation")
                .accessibilityLabel("Stop Generation")
            } else {
                Button(action: submitQuickPrompt) {
                    Image(systemName: "arrow.up.circle.fill").font(.title2)
                        .frame(minWidth: LocalMLXTheme.Metrics.iconButton, minHeight: LocalMLXTheme.Metrics.iconButton)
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
        .padding(.vertical, LocalMLXTheme.Spacing.xs)
        .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.card)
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
