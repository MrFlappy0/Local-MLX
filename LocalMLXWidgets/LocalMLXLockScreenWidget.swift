#if os(iOS)
import SwiftUI
import WidgetKit

private struct LockScreenEntry: TimelineEntry {
    let date: Date
    let snapshot: LocalMLXWidgetSnapshot?
}

/// The Lock Screen widget has nothing to configure.
private struct LockScreenProvider: TimelineProvider {
    func placeholder(in context: Context) -> LockScreenEntry {
        LockScreenEntry(date: .now, snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (LockScreenEntry) -> Void) {
        completion(LockScreenEntry(date: .now, snapshot: LocalMLXWidgetSnapshotStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LockScreenEntry>) -> Void) {
        let now = Date.now
        let snapshot = LocalMLXWidgetSnapshotStore.load()
        let entries = LocalMLXWidgetSnapshot.timelineDates(for: snapshot, from: now)
            .map { LockScreenEntry(date: $0, snapshot: snapshot) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(900))))
    }
}

private struct LockScreenWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LockScreenEntry

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "square.and.pencil")
                        .font(.title2)
                        .accessibilityLabel("New Chat")
                }
            case .accessoryInline:
                Label("New Chat", systemImage: "square.and.pencil")
            default:
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        WidgetBrandMark(size: 18)
                        Text("Local MLX")
                    }
                    .font(.headline)
                    // No chat title here: the Lock Screen is readable by anyone.
                    Text(entry.snapshot?.activeModelName ?? String(localized: "Select a local model"))
                        .font(.caption)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let memory {
                        WidgetMemoryBar(memory: memory, size: .line)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Device Memory")
                            .accessibilityValue(memory.spokenDescription)
                    }
                    HStack {
                        Text("New Chat")
                        Spacer(minLength: 4)
                        memoryMarks
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .widgetURL(URL(string: "localmlx://new-chat"))
        .containerBackground(.clear, for: .widget)
    }

    private var memory: WidgetMemory? { WidgetMemory(entry.snapshot, at: entry.date) }

    /// Symbols, since the Lock Screen keeps neither the red nor much of the dimming. The bar's
    /// accessibility value says the same.
    private var memoryMarks: some View {
        HStack(spacing: 4) {
            if memory?.measure.isOverLimit == true {
                Image(systemName: "exclamationmark.triangle.fill")
            }
            if memory?.isStale == true {
                Image(systemName: "clock")
            }
        }
        .accessibilityHidden(true)
    }
}

struct LocalMLXLockScreenWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LocalMLXLockScreenWidget", provider: LockScreenProvider()) { entry in
            LockScreenWidgetView(entry: entry)
        }
        .configurationDisplayName("New Chat")
        .description("Start a private chat in Local MLX.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

#if DEBUG
#Preview("Lock Screen", as: .accessoryRectangular) {
    LocalMLXLockScreenWidget()
} timeline: {
    LockScreenEntry(date: .now, snapshot: .sample)
    LockScreenEntry(date: .now, snapshot: nil)
}
#endif
#endif
