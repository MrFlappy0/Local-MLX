import AppIntents
import SwiftUI
import WidgetKit
#if os(iOS) && canImport(ActivityKit)
import ActivityKit
#endif

struct LocalMLXWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: LocalMLXWidgetSnapshot?
}

struct LocalMLXWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> LocalMLXWidgetEntry {
        LocalMLXWidgetEntry(
            date: .now,
            snapshot: LocalMLXWidgetSnapshot(
                activeModelName: "Llama-3.2-3B-Instruct-4bit",
                modelStatus: String(localized: "On Device"),
                isGenerating: false,
                lastTokensPerSecond: 48.2,
                loadedModelMemoryBytes: 2_147_483_648,
                recentConversations: [
                    LocalMLXWidgetConversationSummary(
                        id: UUID(),
                        title: String(localized: "Swift Architecture Review"),
                        updatedAt: .now,
                        modelName: "Llama-3.2-3B"
                    ),
                ],
                updatedAt: .now
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (LocalMLXWidgetEntry) -> Void) {
        completion(LocalMLXWidgetEntry(date: .now, snapshot: LocalMLXWidgetSnapshotStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LocalMLXWidgetEntry>) -> Void) {
        let entry = LocalMLXWidgetEntry(date: .now, snapshot: LocalMLXWidgetSnapshotStore.load())
        let refresh = Calendar.current.date(byAdding: .minute, value: 15, to: .now) ?? .now.addingTimeInterval(900)
        completion(Timeline(entries: [entry], policy: .after(refresh)))
    }
}

struct LocalMLXStatusWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LocalMLXWidgetEntry

    private let widgetAccent = Color(red: 0.23, green: 0.48, blue: 0.82)
    private var widgetAccentWash: Color { widgetAccent.opacity(0.11) }

    var body: some View {
        let snapshot = entry.snapshot
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "cpu.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(widgetAccent)
                    .frame(width: 28, height: 28)
                    .background(widgetAccentWash, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 1) {
                    Text("Local MLX")
                        .font(.caption.weight(.semibold))
                    Text(snapshot?.modelStatus ?? String(localized: "Ready"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                if let tps = snapshot?.lastTokensPerSecond {
                    Text("\(tps, format: .number.precision(.fractionLength(1))) tok/s")
                        .font(.caption2.weight(.medium).monospacedDigit())
                        .foregroundStyle(widgetAccent)
                }
            }

            if let modelName = snapshot?.activeModelName {
                Text(modelName)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
            } else {
                Text("Select a local model")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if family != .systemSmall, let recent = snapshot?.recentConversations, !recent.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(recent.prefix(2)) { item in
                        if let conversationURL = URL(string: "localmlx://conversation/\(item.id.uuidString)") {
                            Link(destination: conversationURL) {
                                Label(item.title, systemImage: "bubble.left")
                                    .font(.caption)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                let newChatBadge = Label("New Chat", systemImage: "square.and.pencil")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(widgetAccentWash, in: Capsule())

                if family == .systemSmall {
                    newChatBadge
                } else if let newChatURL = URL(string: "localmlx://new-chat") {
                    Link(destination: newChatURL) {
                        newChatBadge
                    }
                }

                if family != .systemSmall, let modelsURL = URL(string: "localmlx://models") {
                    Link(destination: modelsURL) {
                        Label("Models", systemImage: "square.stack.3d.up")
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                    }
                }
            }
        }
        .widgetURL(URL(string: family == .systemSmall ? "localmlx://new-chat" : "localmlx://chat"))
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct LocalMLXStatusWidget: Widget {
    let kind = "LocalMLXStatusWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: LocalMLXWidgetProvider()) { entry in
            LocalMLXStatusWidgetView(entry: entry)
        }
        .configurationDisplayName("Local MLX")
        .description("Monitor your active on-device model, throughput, and recent chats.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

#if os(iOS) && canImport(ActivityKit)
struct LocalMLXLiveActivityWidget: Widget {
    private let widgetAccent = Color(red: 0.23, green: 0.48, blue: 0.82)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LocalMLXGenerationAttributes.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(context.attributes.modelName, systemImage: "cpu.fill")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Spacer()
                    phaseLabel(context.state)
                }

                HStack {
                    Text(context.state.conversationTitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    if let tps = context.state.tokensPerSecond {
                        Text("\(tps, format: .number.precision(.fractionLength(1))) tok/s")
                            .font(.caption.weight(.medium).monospacedDigit())
                            .foregroundStyle(widgetAccent)
                    }
                    if context.state.phase != .completed {
                        Button(intent: StopGenerationIntent()) {
                            Label("Stop", systemImage: "stop.fill")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .controlSize(.mini)
                    }
                }
            }
            .padding()
            .environment(\.colorScheme, .dark)
            .activityBackgroundTint(.black.opacity(0.75))
            .activitySystemActionForegroundColor(.white)
            .widgetURL(URL(string: "localmlx://chat"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.modelName, systemImage: "cpu.fill")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let tps = context.state.tokensPerSecond {
                        Text("\(tps, format: .number.precision(.fractionLength(1))) tok/s")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(widgetAccent)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 10) {
                        phaseLabel(context.state)
                        Spacer()
                        Text("\(context.state.generatedCharacters.formatted()) chars")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                        if context.state.phase != .completed {
                            Button(intent: StopGenerationIntent()) {
                                Label("Stop", systemImage: "stop.fill")
                                    .font(.caption2.weight(.semibold))
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.red)
                            .controlSize(.mini)
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.phase == .thinking ? "sparkles" : "cpu.fill")
                    .foregroundStyle(widgetAccent)
            } compactTrailing: {
                if let tps = context.state.tokensPerSecond {
                    Text("\(Int(tps.rounded()))/s")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                } else {
                    Image(systemName: "waveform")
                }
            } minimal: {
                Image(systemName: "cpu.fill")
                    .foregroundStyle(widgetAccent)
            }
            .widgetURL(URL(string: "localmlx://chat"))
            .keylineTint(widgetAccent)
        }
    }

    @ViewBuilder
    private func phaseLabel(_ state: LocalMLXGenerationAttributes.ContentState) -> some View {
        switch state.phase {
        case .loading:
            Label("Loading", systemImage: "hourglass")
                .font(.caption)
                .foregroundStyle(.orange)
        case .thinking:
            Label("Thinking", systemImage: "sparkles")
                .font(.caption)
                .foregroundStyle(widgetAccent)
        case .generating:
            Label("Generating", systemImage: "waveform")
                .font(.caption)
                .foregroundStyle(widgetAccent)
        case .completed:
            Label("Done", systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.green)
        }
    }
}
#endif

@main
struct LocalMLXWidgetsBundle: WidgetBundle {
    var body: some Widget {
        LocalMLXStatusWidget()
        #if os(iOS) && canImport(ActivityKit)
        LocalMLXLiveActivityWidget()
        #endif
    }
}
