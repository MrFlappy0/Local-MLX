#if os(iOS)
import SwiftUI
import WidgetKit

private struct LockScreenWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LocalMLXWidgetEntry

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
                    Text("New Chat")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .widgetURL(URL(string: "localmlx://new-chat"))
        .containerBackground(.clear, for: .widget)
    }
}

struct LocalMLXLockScreenWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LocalMLXLockScreenWidget", provider: LocalMLXWidgetProvider()) { entry in
            LockScreenWidgetView(entry: entry)
        }
        .configurationDisplayName("New Chat")
        .description("Start a private chat in Local MLX.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
#endif
