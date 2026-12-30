import SwiftUI

struct ConversationHistoryRow: View {
    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 14
    let conversation: ConversationSummary
    let onOpen: () -> Void
    let onTogglePin: () -> Void
    let onRename: () -> Void
    let onToggleArchive: () -> Void
    let onDelete: () -> Void
    let onExport: (ExportFormat) -> Void
    let onResolveConflictCopy: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            HStack(spacing: 10) {
                Button(action: onOpen) {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: conversation.pinned ? "pin.fill" : "bubble.left.and.bubble.right")
                            .font(.system(size: iconSize, weight: .medium))
                            .foregroundStyle(LocalMLXTheme.accent)
                            .frame(width: 24, height: 24)
                            .padding(.top, 2)

                        VStack(alignment: .leading, spacing: 5) {
                            LocalMLXFlowLayout(spacing: 6, lineSpacing: 4) {
                                Text(conversation.title)
                                    .font(.headline)
                                    .lineLimit(1)
                                    .truncationMode(.middle)

                                if conversation.syncConflictOriginalID != nil {
                                    LocalMLXStatusPill(
                                        title: "Sync Conflict Copy",
                                        symbol: "exclamationmark.triangle.fill",
                                        tint: LocalMLXTheme.warningTint
                                    )
                                }

                                if conversation.archived {
                                    LocalMLXMetricBadge(text: localizedString("In Archive", locale: locale), symbol: "archivebox", tint: .secondary)
                                }

                                if let projectName = conversation.normalizedProjectName {
                                    LocalMLXMetricBadge(
                                        text: projectName,
                                        symbol: "folder",
                                        tint: .secondary
                                    )
                                }
                            }

                            Text(conversation.preview)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)

                            HStack(spacing: 8) {
                                Text(conversation.modelName ?? "Local MLX")
                                Text("·")
                                Text(conversation.updatedAt.formatted(date: .abbreviated, time: .shortened))
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        }

                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHint("Open this local conversation.")

                Menu {
                    if let onResolveConflictCopy {
                        Button("Keep as Separate Conversation", systemImage: "checkmark.circle", action: onResolveConflictCopy)
                        Divider()
                    }
                    Button(conversation.pinned ? "Unpin" : "Pin", systemImage: conversation.pinned ? "pin.slash" : "pin", action: onTogglePin)
                    Button("Rename", systemImage: "pencil", action: onRename)
                    ArchiveMenuButton(isArchived: conversation.archived, action: onToggleArchive)
                    ExportMenuButtons(onExport: onExport)
                    Divider()
                    Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
                } label: {
                    Image(systemName: "ellipsis")
                        #if os(iOS)
                        .frame(width: 44, height: 44)
                        #else
                        .frame(width: 34, height: 34)
                        #endif
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .accessibilityLabel("Conversation actions")
            }

            if let onResolveConflictCopy {
                HStack {
                    Spacer()
                    Button("Keep as Separate Conversation", action: onResolveConflictCopy)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.hairline
                .frame(height: 1)
        }
        .contextMenu {
            if let onResolveConflictCopy {
                Button("Keep as Separate Conversation", systemImage: "checkmark.circle", action: onResolveConflictCopy)
                Divider()
            }
            Button(conversation.pinned ? "Unpin" : "Pin", systemImage: conversation.pinned ? "pin.slash" : "pin", action: onTogglePin)
            Button("Rename", systemImage: "pencil", action: onRename)
            ArchiveMenuButton(isArchived: conversation.archived, action: onToggleArchive)
            ExportMenuButtons(onExport: onExport)
            Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
        }
    }
}

private struct ArchiveMenuButton: View {
    let isArchived: Bool
    let action: () -> Void

    var body: some View {
        Button(
            isArchived ? "Unarchive" : "Archive",
            systemImage: isArchived ? "tray.and.arrow.up" : "archivebox",
            action: action
        )
    }
}

/// The three formats a chat can leave the app in.
private struct ExportMenuButtons: View {
    let onExport: (ExportFormat) -> Void

    var body: some View {
        Button("Export as Markdown", systemImage: "square.and.arrow.up") { onExport(.markdown) }
        Button("Export as PDF", systemImage: "doc.richtext") { onExport(.pdf) }
        Button("Export as Word", systemImage: "doc.text") { onExport(.word) }
    }
}
