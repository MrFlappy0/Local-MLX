import AppIntents
import SwiftUI
import WidgetKit

struct LocalMLXWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: LocalMLXWidgetSnapshot?
}

/// For the Lock Screen widget, which has nothing to configure.
struct LocalMLXWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> LocalMLXWidgetEntry {
        LocalMLXWidgetEntry(date: .now, snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (LocalMLXWidgetEntry) -> Void) {
        completion(LocalMLXWidgetEntry(date: .now, snapshot: LocalMLXWidgetSnapshotStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LocalMLXWidgetEntry>) -> Void) {
        let entry = LocalMLXWidgetEntry(date: .now, snapshot: LocalMLXWidgetSnapshotStore.load())
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(900))))
    }
}

/// Talk, Write and Summarize, with the chats the person chose to keep at hand.
struct LocalMLXStatusWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LocalMLXStatusEntry

    var body: some View {
        Group {
            // With the app lock on there is nothing to show but the buttons.
            if entry.isLocked {
                buttons(family == .systemMedium ? .tile : .row, stacked: family != .systemMedium)
            } else {
                switch family {
                case .systemSmall: small
                case .systemLarge: large
                default: medium
                }
            }
        }
        .widgetURL(widgetLink.url)
        .containerBackground(.fill.tertiary, for: .widget)
    }

    /// A small widget cannot hold links, so tapping it outside the buttons opens the chat it names.
    private var widgetLink: LocalMLXDeepLink {
        if family == .systemSmall, let chat = entry.chats.first {
            return .conversation(chat.id)
        }
        return .chat
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 8) {
            header(showsModel: false)
            Group {
                if let chat = entry.chats.first {
                    Text(chat.title)
                        .font(.subheadline.weight(.medium))
                        .privacySensitive()
                } else {
                    Text(entry.emptyTitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            buttons(.icon)
                .frame(height: 36)
        }
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 8) {
            header(showsModel: true)
            chatList(limit: 2, showsDate: false)
            buttons(.compact)
                .frame(height: 34)
        }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 10) {
            header(showsModel: false)
            buttons(.tile)
                .frame(height: 58)
            chatList(limit: 5, showsDate: true)
            modelFooter
        }
    }

    private func header(showsModel: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "cpu.fill")
                .foregroundStyle(LocalMLXWidgetStyle.accent)
                .widgetAccentable()
                .accessibilityHidden(true)
            Text(entry.listTitle)
                .privacySensitive(entry.source == .project)
                .lineLimit(1)
                .layoutPriority(1)
            Spacer(minLength: 4)
            if showsModel, let model = entry.snapshot?.activeModelName {
                Text(model)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .font(.caption.weight(.semibold))
    }

    @ViewBuilder
    private func chatList(limit: Int, showsDate: Bool) -> some View {
        let chats = entry.chats.prefix(limit)
        if chats.isEmpty {
            VStack(spacing: 4) {
                Image(systemName: "bubble.left.and.bubble.right")
                    .font(showsDate ? .title2 : .body)
                    .accessibilityHidden(true)
                Text(entry.emptyTitle)
                    .font(.caption)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(chats) { chat in
                    chatRow(chat, showsDate: showsDate)
                        .frame(maxHeight: showsDate ? 32 : .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    @ViewBuilder
    private func chatRow(_ chat: LocalMLXWidgetConversationSummary, showsDate: Bool) -> some View {
        if let url = LocalMLXDeepLink.conversation(chat.id).url {
            Link(destination: url) {
                HStack(spacing: 8) {
                    Image(systemName: "bubble.left")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(chat.title)
                        .lineLimit(1)
                        .privacySensitive()
                    Spacer(minLength: 4)
                    if showsDate {
                        Text(chat.updatedAt, format: .relative(presentation: .named, unitsStyle: .abbreviated))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .font(.caption)
                .frame(maxHeight: .infinity)
            }
        }
    }

    private var modelFooter: some View {
        HStack(spacing: 6) {
            Text(entry.snapshot?.activeModelName ?? String(localized: "Select a local model"))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            if let speed = entry.snapshot?.lastTokensPerSecond {
                Text("\(speed, format: .number.precision(.fractionLength(1))) tok/s")
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }

    private func buttons(_ style: QuickActionButton.Style, stacked: Bool = false) -> some View {
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            ForEach(LocalMLXQuickAction.allCases, id: \.self) { action in
                QuickActionButton(action: action, style: style)
            }
        }
    }
}

private struct QuickActionButton: View {
    enum Style {
        /// The symbol alone.
        case icon
        /// Symbol and name side by side, in a short bar.
        case compact
        /// Symbol above name.
        case tile
        /// A full-width line.
        case row
    }

    let action: LocalMLXQuickAction
    let style: Style

    var body: some View {
        switch action {
        case .talk: button(LocalMLXTalkIntent(), title: "Talk", symbol: "waveform")
        case .write: button(LocalMLXWriteIntent(), title: "Write", symbol: "square.and.pencil")
        case .summarizeClipboard:
            button(
                LocalMLXSummarizeClipboardIntent(),
                title: "Summarize",
                symbol: "doc.on.clipboard",
                spokenTitle: "Summarize Clipboard"
            )
        }
    }

    private func button(
        _ intent: some AppIntent,
        title: LocalizedStringKey,
        symbol: String,
        spokenTitle: LocalizedStringKey? = nil
    ) -> some View {
        Button(intent: intent) {
            label(title: title, symbol: symbol)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // A translucent fill stays readable when the system tints or clears the widget.
                .background(.fill.secondary, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(spokenTitle ?? title))
    }

    @ViewBuilder
    private func label(title: LocalizedStringKey, symbol: String) -> some View {
        let icon = Image(systemName: symbol)
            .foregroundStyle(LocalMLXWidgetStyle.accent)
            .widgetAccentable()
        let name = Text(title)
            .lineLimit(1)
            .minimumScaleFactor(0.7)

        switch style {
        case .icon:
            icon.font(.body.weight(.semibold))
        case .compact:
            HStack(spacing: 4) {
                icon
                name
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 6)
        case .tile:
            VStack(spacing: 4) {
                icon.font(.title3.weight(.semibold))
                name.font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 4)
        case .row:
            HStack(spacing: 8) {
                icon.frame(width: 18)
                name
                Spacer(minLength: 0)
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
        }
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
private let previewEntries = [
    LocalMLXStatusEntry(date: .now, snapshot: .sample, source: .recent, projectName: nil),
    LocalMLXStatusEntry(date: .now, snapshot: nil, source: .pinned, projectName: nil),
    LocalMLXStatusEntry(
        date: .now,
        snapshot: LocalMLXWidgetSnapshot(
            activeModelName: nil,
            modelStatus: "",
            isGenerating: false,
            lastTokensPerSecond: nil,
            loadedModelMemoryBytes: nil,
            recentConversations: [],
            isLocked: true,
            updatedAt: .now
        ),
        source: .recent,
        projectName: nil
    ),
]

#Preview("Small", as: .systemSmall) {
    LocalMLXStatusWidget()
} timeline: {
    previewEntries[0]
    previewEntries[1]
    previewEntries[2]
}

#Preview("Medium", as: .systemMedium) {
    LocalMLXStatusWidget()
} timeline: {
    previewEntries[0]
    previewEntries[1]
    previewEntries[2]
}

#Preview("Large", as: .systemLarge) {
    LocalMLXStatusWidget()
} timeline: {
    previewEntries[0]
    previewEntries[1]
    previewEntries[2]
}
#endif
