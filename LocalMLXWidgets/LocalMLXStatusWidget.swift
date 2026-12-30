import AppIntents
import SwiftUI
import WidgetKit

/// The memory the loaded model takes, then Talk, Write, Summarize and the chats kept at hand.
struct LocalMLXStatusWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LocalMLXStatusEntry

    private var memory: WidgetMemory? { WidgetMemory(entry.snapshot, at: entry.date) }

    private var model: String? {
        entry.snapshot?.activeModelName.map { LocalMLXModelName.short($0, dropsChatSuffix: true) }
    }

    /// Names what the figure beside it measures.
    private var memoryTitle: String {
        if let model { return model }
        return memory == nil ? entry.listTitle : String(localized: "No Model Loaded")
    }

    var body: some View {
        Group {
            // With the app lock on there is nothing to show but the buttons.
            if entry.isLocked {
                WidgetActionButtons(
                    style: family == .systemMedium ? .tile : .row,
                    isStacked: family != .systemMedium
                )
            } else {
                switch family {
                case .systemSmall: small
                case .systemLarge: large
                default: medium
                }
            }
        }
        .widgetURL(widgetLink.url)
        .containerBackground(GaugePalette.raised.color, for: .widget)
    }

    /// A small widget cannot hold links, so tapping it outside the buttons opens the chat it names.
    private var widgetLink: LocalMLXDeepLink {
        if family == .systemSmall, let chat = entry.chats.first {
            return .conversation(chat.id)
        }
        return .chat
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            header(entry.source == .recent ? memoryTitle : entry.listTitle)
            if let memory {
                WidgetMemoryFigure(memory: memory)
                WidgetMemoryBar(memory: memory)
                    .padding(.vertical, 2)
            }
            chatTitle
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if let memory, WidgetMemoryNotice.isNeeded(for: memory) {
                WidgetMemoryNotice(memory: memory, isCompact: true)
            }
            WidgetActionButtons(style: .icon)
                .frame(height: 34)
        }
    }

    private var chatTitle: some View {
        Group {
            if let chat = entry.chats.first {
                ViewThatFits(in: .vertical) {
                    Text(chat.title).lineLimit(2)
                    Text(chat.title).lineLimit(1)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(WidgetInk.primary)
                .privacySensitive()
            } else {
                Text(entry.emptyTitle)
                    .font(.caption)
                    .foregroundStyle(WidgetInk.secondary)
                    .lineLimit(2)
            }
        }
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let memory {
                header(memoryTitle) { WidgetMemorySummary(memory: memory) }
                WidgetMemoryBar(memory: memory)
                if WidgetMemoryNotice.isNeeded(for: memory) {
                    WidgetMemoryNotice(memory: memory)
                }
                if entry.source != .recent {
                    listHeading
                }
            } else {
                header(entry.listTitle) {
                    if let model {
                        Text(model)
                            .font(.caption)
                            .foregroundStyle(WidgetInk.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }
            ViewThatFits(in: .vertical) {
                WidgetChatList(entry: entry, limit: 2, showsDate: false)
                    .frame(minHeight: 36)
                WidgetChatList(entry: entry, limit: 1, showsDate: false)
            }
            WidgetActionButtons(style: .compact)
                .frame(height: 30)
        }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let memory {
                header(memoryTitle) { WidgetMemorySummary(memory: memory) }
                WidgetMemoryBar(memory: memory)
            } else {
                header(entry.listTitle)
            }
            WidgetActionButtons(style: .tile)
                .frame(height: 58)
            if memory != nil {
                listHeading
            }
            WidgetChatList(entry: entry, limit: 5, showsDate: true)
            footer
        }
    }

    private var listHeading: some View {
        Text(entry.listTitle)
            .font(.caption.weight(.semibold))
            .foregroundStyle(WidgetInk.secondary)
            .lineLimit(1)
            .privacySensitive(entry.source == .project)
    }

    @ViewBuilder
    private var footer: some View {
        if let memory {
            if WidgetMemoryNotice.isNeeded(for: memory) || entry.snapshot?.lastTokensPerSecond != nil {
                HStack(spacing: 6) {
                    if WidgetMemoryNotice.isNeeded(for: memory) {
                        WidgetMemoryNotice(memory: memory)
                    }
                    Spacer(minLength: 4)
                    speed
                }
            }
        } else {
            HStack(spacing: 6) {
                Text(entry.snapshot?.activeModelName ?? String(localized: "Select a local model"))
                    .font(.caption)
                    .foregroundStyle(WidgetInk.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                speed
            }
        }
    }

    @ViewBuilder
    private var speed: some View {
        if let speed = entry.snapshot?.lastTokensPerSecond {
            Text("\(speed, format: .number.precision(.fractionLength(1))) tok/s")
                .font(.caption.monospacedDigit())
                .foregroundStyle(WidgetInk.secondary)
                .lineLimit(1)
        }
    }

    private func header(_ title: String) -> some View {
        header(title) { EmptyView() }
    }

    private func header(_ title: String, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: 6) {
            WidgetBrandMark(size: 18)
            Text(title)
                .foregroundStyle(WidgetInk.primary)
                .privacySensitive(entry.source == .project)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            trailing()
                .layoutPriority(1)
        }
        .font(.caption.weight(.semibold))
    }
}

struct LocalMLXStatusWidget: Widget {
    /// Unchanged, so widgets already placed stay where they are.
    let kind = "LocalMLXStatusWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: LocalMLXWidgetConfigurationIntent.self,
            provider: LocalMLXStatusProvider()
        ) { entry in
            LocalMLXStatusWidgetView(entry: entry)
        }
        .configurationDisplayName("Local MLX")
        .description("Talk, write or summarize, and reopen your chats.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

#if DEBUG
/// Loaded, never published, locked, out of date: the canvas follows the dates, so each one is distinct.
private let previewStart = Date.now
private let previewEntries = [
    LocalMLXStatusEntry(date: previewStart, snapshot: .sample, source: .recent, projectName: nil),
    LocalMLXStatusEntry(date: previewStart + 1, snapshot: nil, source: .pinned, projectName: nil),
    LocalMLXStatusEntry(
        date: previewStart + 2,
        snapshot: LocalMLXWidgetSnapshot(
            activeModelName: nil,
            modelStatus: "",
            isGenerating: false,
            lastTokensPerSecond: nil,
            loadedModelMemoryBytes: nil,
            recentConversations: [],
            isLocked: true,
            updatedAt: previewStart
        ),
        source: .recent,
        projectName: nil
    ),
    LocalMLXStatusEntry(date: previewStart + 3600, snapshot: .sample, source: .recent, projectName: nil),
]

#Preview("Small", as: .systemSmall) {
    LocalMLXStatusWidget()
} timeline: {
    previewEntries[0]
    previewEntries[1]
    previewEntries[2]
    previewEntries[3]
}

#Preview("Medium", as: .systemMedium) {
    LocalMLXStatusWidget()
} timeline: {
    previewEntries[0]
    previewEntries[1]
    previewEntries[2]
    previewEntries[3]
}

#Preview("Large", as: .systemLarge) {
    LocalMLXStatusWidget()
} timeline: {
    previewEntries[0]
    previewEntries[1]
    previewEntries[2]
    previewEntries[3]
}
#endif
