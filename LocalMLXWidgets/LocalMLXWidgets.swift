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
    /// Same terracotta as the app accent (dark appearance), so the island matches the chat.
    private let widgetAccent = Color(red: 0.90, green: 0.56, blue: 0.41)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LocalMLXGenerationAttributes.self) { context in
            // Lock Screen and Mac menu bar presentation.
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Label(context.attributes.modelName, systemImage: "cpu.fill")
                        .font(.headline)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    phaseLabel(context.state)
                }

                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    metric(
                        value: context.state.tokensPerSecond.map { $0.formatted(.number.precision(.fractionLength(1))) } ?? "–",
                        caption: "tok/s"
                    )
                    metric(
                        value: context.state.generatedCharacters.formatted(),
                        caption: "characters"
                    )
                    Spacer(minLength: 8)
                    if context.state.phase != .completed {
                        stopButton
                    }
                }

                Text(context.state.conversationTitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(16)
            .environment(\.colorScheme, .dark)
            .activityBackgroundTint(.black.opacity(0.72))
            .activitySystemActionForegroundColor(.white)
            .widgetURL(URL(string: "localmlx://chat"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.attributes.modelName)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        phaseLabel(context.state)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(context.state.tokensPerSecond.map { $0.formatted(.number.precision(.fractionLength(0))) } ?? "–")
                            .font(.title2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(widgetAccent)
                        Text("tok/s")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 10) {
                        if context.state.phase != .completed {
                            ProgressView()
                                .progressViewStyle(.linear)
                                .tint(widgetAccent)
                        }
                        HStack(spacing: 10) {
                            Text(context.state.conversationTitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            if context.state.phase != .completed {
                                stopButton
                            }
                        }
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: context.state.phase == .thinking ? "sparkles" : "cpu.fill")
                    .foregroundStyle(widgetAccent)
            } compactTrailing: {
                if let tps = context.state.tokensPerSecond {
                    Text(tps.formatted(.number.precision(.fractionLength(0))))
                        .font(.caption.weight(.semibold).monospacedDigit())
                } else {
                    Image(systemName: context.state.phase == .completed ? "checkmark" : "waveform")
                        .foregroundStyle(.secondary)
                }
            } minimal: {
                Image(systemName: context.state.phase == .completed ? "checkmark" : "cpu.fill")
                    .foregroundStyle(widgetAccent)
            }
            .widgetURL(URL(string: "localmlx://chat"))
            .keylineTint(widgetAccent)
        }
    }

    private var stopButton: some View {
        Button(intent: StopGenerationIntent()) {
            Label("Stop", systemImage: "stop.fill")
                .font(.caption.weight(.semibold))
                .labelStyle(.titleAndIcon)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .tint(.red)
        .controlSize(.small)
    }

    private func metric(value: String, caption: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(widgetAccent)
            Text(caption)
                .font(.caption2)
                .foregroundStyle(.secondary)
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
