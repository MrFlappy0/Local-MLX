#if os(macOS)
import AppKit
import SwiftUI

/// Avatar, model switcher and state.
struct MenuBarHeader: View {
    let coordinator: AppCoordinator

    private var chat: LocalChatViewModel { coordinator.chatViewModel }
    private var library: LocalModelLibrary { coordinator.modelLibrary }

    var body: some View {
        HStack(spacing: 10) {
            LocalMLXAvatar(size: 38, mood: mood, isAnimated: chat.isGenerating)

            VStack(alignment: .leading, spacing: 1) {
                Text("Local MLX")
                    .font(.headline)

                Menu {
                    ForEach(library.models + [.appleIntelligence]) { model in
                        Toggle(isOn: Binding(
                            get: { library.selectedModel?.id == model.id },
                            set: { _ in Task { await coordinator.useModel(model) } }
                        )) {
                            Text(model.name)
                        }
                    }
                } label: {
                    Text(library.selectedModel?.name ?? localizedString("No model selected"))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .menuStyle(.borderlessButton)
                .fixedSize(horizontal: false, vertical: true)
                .font(.caption)
                .disabled(chat.isGenerating || chat.isLoadingModel)
                .accessibilityLabel("Model")
            }

            Spacer(minLength: 4)

            status
        }
    }

    private var mood: AvatarMood {
        if chat.isGenerating || chat.isLoadingModel { return .thinking }
        return chat.loadedModelID == nil ? .sleeping : .idle
    }

    @ViewBuilder
    private var status: some View {
        if chat.isLoadingModel {
            LocalMLXStatusPill(title: "Loading", symbol: "hourglass", tint: LocalMLXTheme.warningTint)
        } else if chat.isGenerating {
            LocalMLXStatusPill(title: "Active", symbol: "waveform", tint: LocalMLXTheme.accent)
        } else if chat.loadedModelID != nil {
            LocalMLXStatusPill(title: "Ready", symbol: "checkmark.circle.fill", tint: LocalMLXTheme.successTint)
        } else {
            LocalMLXStatusPill(title: "Idle", symbol: "moon.zzz", tint: LocalMLXTheme.Ink.secondary)
        }
    }
}

/// The reply being written, or the last one, with copy.
struct MenuBarReplyCard: View {
    let chat: LocalChatViewModel

    @Environment(\.locale) private var locale

    private var reply: String {
        chat.messages.last { $0.role == .assistant }?.content
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    var body: some View {
        if !reply.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(chat.isGenerating ? "Writing…" : "Last reply")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    Spacer()
                    if chat.isGenerating, let speed = chat.liveTokensPerSecond {
                        Text("\(speed.formatted(.number.precision(.fractionLength(1)).locale(locale))) tok/s")
                            .font(LocalMLXTheme.Typography.readout)
                            .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    } else if !chat.isGenerating {
                        Button("Copy", systemImage: "doc.on.doc") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(reply, forType: .string)
                        }
                        .buttonStyle(.gaugeIcon)
                        .help("Copy")
                    }
                }
                // While writing, the end of the text is what is new.
                Text(verbatim: chat.isGenerating ? String(reply.suffix(160)) : String(reply.prefix(240)))
                    .font(.callout)
                    .lineLimit(3)
                    .truncationMode(chat.isGenerating ? .head : .tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding([.horizontal, .bottom], LocalMLXTheme.Spacing.md)
            // The copy button is taller than the title beside it.
            .padding(.top, chat.isGenerating ? LocalMLXTheme.Spacing.md : LocalMLXTheme.Spacing.xs)
            .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.card)
        }
    }
}

struct MenuBarRecentList: View {
    let chat: LocalChatViewModel
    let onOpen: (ConversationSummary) -> Void

    var body: some View {
        if !chat.recentConversations.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text("Recent")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .padding(.horizontal, LocalMLXTheme.Metrics.rowPadding)
                    .accessibilityAddTraits(.isHeader)

                ForEach(chat.recentConversations.filter { !$0.archived }.prefix(4)) { conversation in
                    Button {
                        onOpen(conversation)
                    } label: {
                        HStack {
                            Text(verbatim: conversation.title)
                                .lineLimit(1)
                            Spacer()
                            Text(conversation.updatedAt, format: .relative(presentation: .named))
                                .font(LocalMLXTheme.Typography.metadata)
                                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                        }
                    }
                    .buttonStyle(.gaugeRow())
                    .disabled(chat.isGenerating)
                }
            }
        }
    }
}

/// Memory use and iCloud state, shown only when there is something to say.
struct MenuBarSystemCard: View {
    let coordinator: AppCoordinator

    private var chat: LocalChatViewModel { coordinator.chatViewModel }
    private var sync: ICloudSyncController { coordinator.sync }

    var body: some View {
        let reading = chat.memoryReading
        if MenuBarMemoryCard.hasMeasure(reading) || chat.loadedModelID != nil {
            MenuBarMemoryCard(
                reading: reading,
                canUnload: chat.loadedModelID != nil,
                isUnloadDisabled: chat.isGenerating
            ) {
                Task { _ = await chat.unloadModel() }
            }
        }
        if sync.isEnabled {
            cloudRow
        }
    }

    private var cloudRow: some View {
        HStack {
            Label {
                if let error = sync.error {
                    Text(verbatim: error).lineLimit(2)
                } else if let date = sync.lastSyncDate {
                    Text("iCloud synced \(Text(date, format: .relative(presentation: .named)))")
                } else {
                    Text("iCloud sync is on")
                }
            } icon: {
                Image(systemName: sync.error == nil ? "checkmark.icloud" : "exclamationmark.icloud")
            }
            Spacer()
            Button("Sync Now") {
                Task { await sync.syncNow() }
            }
            .controlSize(.small)
            .disabled(sync.isSyncing)
        }
        .font(LocalMLXTheme.Typography.metadata)
        .foregroundStyle(LocalMLXTheme.Ink.secondary)
        .padding(.horizontal, LocalMLXTheme.Spacing.xs)
    }
}

/// The window actions: start over, open the app, settings and quit.
struct MenuBarFooter: View {
    let isNewChatDisabled: Bool
    let onNewChat: () -> Void
    let onOpenWindow: () -> Void

    var body: some View {
        HStack(spacing: LocalMLXTheme.Spacing.xs) {
            Button("New Chat", systemImage: "square.and.pencil", action: onNewChat)
                .buttonStyle(.gaugeChip)
                .disabled(isNewChatDisabled)

            Button("Open Window", systemImage: "macwindow", action: onOpenWindow)
                .buttonStyle(.gaugeChip)

            Spacer()

            SettingsLink {
                Label("Settings", systemImage: "gearshape")
            }
            .buttonStyle(.gaugeIcon)
            .simultaneousGesture(TapGesture().onEnded { NSApp.activate() })
            .help("Settings")

            Button("Quit", systemImage: "power") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.gaugeIcon)
            .help("Quit")
        }
    }
}

#Preview("Reply, recent and footer") {
    let messages = [
        ChatMessage(id: UUID(), role: .user, content: "Give me a simple bread recipe."),
        ChatMessage(
            id: UUID(),
            role: .assistant,
            content: "Mix 500 g of flour, 350 ml of water, 10 g of salt and 5 g of yeast, then let it rise for two hours."
        ),
    ]
    let chat = LocalChatViewModel(
        previewModel: LocalModel(
            id: UUID(),
            name: "mlx-community/Qwen3-8B-4bit",
            directoryName: "preview",
            importedAt: .now,
            kind: .text
        ),
        messages: messages
    )
    chat.recentConversations = ["Bread recipe", "Actor isolation in Swift"].map {
        ConversationSummary(LocalConversation(title: $0))
    }
    return VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
        MenuBarReplyCard(chat: chat)
        MenuBarRecentList(chat: chat) { _ in }
        Divider()
        MenuBarFooter(isNewChatDisabled: false, onNewChat: {}, onOpenWindow: {})
    }
    .padding(LocalMLXTheme.Spacing.md)
    .frame(width: 350)
}
#endif
