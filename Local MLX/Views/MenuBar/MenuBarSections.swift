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
            LocalMLXStatusPill(title: "Idle", symbol: "moon.zzz", tint: .secondary)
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
                        .foregroundStyle(.secondary)
                    Spacer()
                    if chat.isGenerating, let speed = chat.liveTokensPerSecond {
                        Text("\(speed.formatted(.number.precision(.fractionLength(1)).locale(locale))) tok/s")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    } else if !chat.isGenerating {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(reply, forType: .string)
                        } label: {
                            Image(systemName: "doc.on.doc")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Copy")
                        .accessibilityLabel("Copy")
                    }
                }
                // While writing, the end of the text is what is new.
                Text(verbatim: chat.isGenerating ? String(reply.suffix(160)) : String(reply.prefix(240)))
                    .font(.callout)
                    .lineLimit(3)
                    .truncationMode(chat.isGenerating ? .head : .tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(10)
            .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.medium)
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
                    .foregroundStyle(.secondary)

                ForEach(chat.recentConversations.prefix(4)) { conversation in
                    Button {
                        onOpen(conversation)
                    } label: {
                        HStack {
                            Text(verbatim: conversation.title)
                                .lineLimit(1)
                            Spacer()
                            Text(conversation.updatedAt, format: .relative(presentation: .named))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 3)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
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
        if chat.loadedModelID != nil || sync.isEnabled {
            VStack(spacing: 8) {
                if chat.loadedModelID != nil {
                    HStack {
                        Label {
                            if let snapshot = chat.gpuMemorySnapshot {
                                Text("GPU Memory \(formattedBytes(Int64(snapshot.activeBytes), style: .memory))")
                            } else {
                                Text("GPU Memory")
                            }
                        } icon: {
                            Image(systemName: "memorychip")
                        }
                        Spacer()
                        Button("Unload Model") {
                            Task { _ = await chat.unloadModel() }
                        }
                        .controlSize(.small)
                        .disabled(chat.isGenerating)
                    }
                }

                if sync.isEnabled {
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
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}
#endif
