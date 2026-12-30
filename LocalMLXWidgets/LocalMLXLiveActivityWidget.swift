#if os(iOS) && canImport(ActivityKit)
import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

private typealias GenerationState = LocalMLXGenerationAttributes.ContentState

/// The reply being written, on the Lock Screen and in the Dynamic Island.
struct LocalMLXLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LocalMLXGenerationAttributes.self) { context in
            LockScreenActivityView(attributes: context.attributes, state: context.state)
                .environment(\.colorScheme, .dark)
                .activityBackgroundTint(.black.opacity(0.78))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "localmlx://chat"))
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    LocalMLXAvatar(size: 46, mood: state.mood)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.conversationTitle)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        PhaseLabel(phase: state.phase)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if state.phase != .completed {
                        ElapsedTime(startedAt: context.attributes.startedAt)
                            .font(.subheadline.monospacedDigit())
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    // One row with Stop: the island clips anything taller.
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            ActivityMetrics(state: state)
                                .minimumScaleFactor(0.8)
                            Text(context.attributes.modelName)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if state.phase != .completed {
                            StopButton()
                        }
                    }
                    .padding(.horizontal, 6)
                }
            } compactLeading: {
                LocalMLXAvatar(size: 24, mood: state.mood)
            } compactTrailing: {
                CompactStatus(startedAt: context.attributes.startedAt, state: state)
            } minimal: {
                LocalMLXAvatar(size: 22, mood: state.mood)
            }
            .widgetURL(URL(string: "localmlx://chat"))
            .keylineTint(LocalMLXWidgetStyle.accent)
        }
    }
}

private extension GenerationState {
    var mood: AvatarMood {
        switch phase {
        case .loading, .thinking: .thinking
        case .generating: .idle
        case .completed: .sleeping
        }
    }
}

private struct LockScreenActivityView: View {
    let attributes: LocalMLXGenerationAttributes
    let state: GenerationState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                LocalMLXAvatar(size: 36, mood: state.mood)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.conversationTitle)
                        .font(.headline)
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        PhaseLabel(phase: state.phase)
                        Text(verbatim: "·")
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text(attributes.modelName)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .font(.caption)
                }
                Spacer(minLength: 8)
                if state.phase != .completed {
                    ElapsedTime(startedAt: attributes.startedAt)
                        .font(.subheadline.monospacedDigit())
                }
            }
            ActivityMetrics(state: state)
            if state.phase != .completed {
                StopButton()
            }
        }
        .padding(16)
    }
}

/// Speed and length of the reply.
private struct ActivityMetrics: View {
    let state: GenerationState

    var body: some View {
        HStack(spacing: 6) {
            metric(state.tokensPerSecond.map { $0.formatted(.number.precision(.fractionLength(1))) } ?? "–", "tok/s")
            Text(verbatim: "·")
                .accessibilityHidden(true)
            metric(state.generatedCharacters.formatted(), "characters")
        }
        .font(.subheadline.monospacedDigit())
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private func metric(_ value: String, _ unit: LocalizedStringKey) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: value)
                .foregroundStyle(.primary)
                .contentTransition(.numericText())
            Text(unit)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Neutral: stopping loses nothing, and red is kept for errors.
private struct StopButton: View {
    var body: some View {
        Button(intent: StopGenerationIntent()) {
            Label("Stop", systemImage: "stop.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(minHeight: 36)
                .background(.white.opacity(0.14), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Counts up on its own, without updates from the app.
private struct ElapsedTime: View {
    let startedAt: Date

    var body: some View {
        Text(timerInterval: startedAt...startedAt.addingTimeInterval(3_600), countsDown: false)
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: 56, alignment: .trailing)
            .accessibilityLabel("Elapsed")
            .accessibilityValue(Text(timerInterval: startedAt...startedAt.addingTimeInterval(3_600), countsDown: false))
    }
}

private struct CompactStatus: View {
    let startedAt: Date
    let state: GenerationState

    var body: some View {
        Group {
            if state.phase == .completed {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(GaugePalette.success.color)
                    .accessibilityLabel("Done")
            } else if let speed = state.tokensPerSecond {
                Text("\(speed.formatted(.number.precision(.fractionLength(0)))) t/s")
                    .foregroundStyle(LocalMLXWidgetStyle.accent)
            } else {
                ElapsedTime(startedAt: startedAt)
                    .foregroundStyle(LocalMLXWidgetStyle.accent)
                    .frame(maxWidth: 40)
            }
        }
        .font(.caption.weight(.semibold).monospacedDigit())
        // The island is black in both appearances.
        .environment(\.colorScheme, .dark)
    }
}

private struct PhaseLabel: View {
    let phase: GenerationState.Phase

    var body: some View {
        Group {
            switch phase {
            case .loading:
                Label("Loading", systemImage: "hourglass").foregroundStyle(GaugePalette.warning.color)
            case .thinking:
                Label("Thinking", systemImage: "sparkles").foregroundStyle(LocalMLXWidgetStyle.accent)
            case .generating:
                Label("Generating", systemImage: "waveform").foregroundStyle(LocalMLXWidgetStyle.accent)
            case .completed:
                Label("Done", systemImage: "checkmark.circle.fill").foregroundStyle(GaugePalette.success.color)
            }
        }
        .font(.caption)
        .lineLimit(1)
        .fixedSize()
        .environment(\.colorScheme, .dark)
    }
}

#if DEBUG
private let previewAttributes = LocalMLXGenerationAttributes(
    modelName: "Qwen3-4B-4bit",
    startedAt: .now.addingTimeInterval(-12)
)

private let previewState = GenerationState(
    phase: .generating,
    generatedCharacters: 1240,
    tokensPerSecond: 44,
    conversationTitle: "Bread recipe"
)

#Preview("Expanded", as: .dynamicIsland(.expanded), using: previewAttributes) {
    LocalMLXLiveActivityWidget()
} contentStates: {
    previewState
}

#Preview("Compact", as: .dynamicIsland(.compact), using: previewAttributes) {
    LocalMLXLiveActivityWidget()
} contentStates: {
    previewState
}

#Preview("Lock Screen", as: .content, using: previewAttributes) {
    LocalMLXLiveActivityWidget()
} contentStates: {
    previewState
}
#endif
#endif
