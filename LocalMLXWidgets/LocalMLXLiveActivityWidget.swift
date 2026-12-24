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
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        ActivityMetrics(attributes: context.attributes, state: state)
                        Text(context.attributes.modelName)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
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
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                LocalMLXAvatar(size: 40, mood: state.mood)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.conversationTitle)
                        .font(.headline)
                        .lineLimit(1)
                    Text(attributes.modelName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 8)
                PhaseLabel(phase: state.phase)
            }
            ActivityMetrics(attributes: attributes, state: state)
        }
        .padding(16)
    }
}

/// Elapsed time, speed and length, with Stop while the reply is being written.
private struct ActivityMetrics: View {
    let attributes: LocalMLXGenerationAttributes
    let state: GenerationState

    var body: some View {
        HStack(spacing: 18) {
            if state.phase != .completed {
                metric("Elapsed") {
                    ElapsedTime(startedAt: attributes.startedAt)
                        .frame(maxWidth: 56, alignment: .leading)
                }
            }
            metric("tok/s") {
                Text(state.tokensPerSecond.map { $0.formatted(.number.precision(.fractionLength(1))) } ?? "–")
            }
            metric("characters") {
                Text(state.generatedCharacters.formatted())
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 0)
            if state.phase != .completed {
                Button(intent: StopGenerationIntent()) {
                    Image(systemName: "stop.fill")
                        .font(.body.weight(.semibold))
                        .frame(width: 36, height: 36)
                        .background(.red, in: Circle())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Stop")
            }
        }
    }

    private func metric(_ caption: LocalizedStringKey, @ViewBuilder value: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            value()
                .font(.title3.weight(.semibold).monospacedDigit())
                .lineLimit(1)
            Text(caption)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

/// Counts up on its own, without updates from the app.
private struct ElapsedTime: View {
    let startedAt: Date

    var body: some View {
        Text(timerInterval: startedAt...startedAt.addingTimeInterval(3_600), countsDown: false)
    }
}

private struct CompactStatus: View {
    let startedAt: Date
    let state: GenerationState

    var body: some View {
        Group {
            if state.phase == .completed {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else if let speed = state.tokensPerSecond {
                Text("\(speed.formatted(.number.precision(.fractionLength(0)))) t/s")
            } else {
                ElapsedTime(startedAt: startedAt)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 40)
            }
        }
        .font(.caption.weight(.semibold).monospacedDigit())
        .foregroundStyle(LocalMLXWidgetStyle.accent)
    }
}

private struct PhaseLabel: View {
    let phase: GenerationState.Phase

    var body: some View {
        Group {
            switch phase {
            case .loading:
                Label("Loading", systemImage: "hourglass").foregroundStyle(.orange)
            case .thinking:
                Label("Thinking", systemImage: "sparkles").foregroundStyle(LocalMLXWidgetStyle.accent)
            case .generating:
                Label("Generating", systemImage: "waveform").foregroundStyle(LocalMLXWidgetStyle.accent)
            case .completed:
                Label("Done", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            }
        }
        .font(.caption)
    }
}

#if DEBUG
private let previewAttributes = LocalMLXGenerationAttributes(modelName: "Qwen3-4B-4bit", startedAt: .now.addingTimeInterval(-12))

#Preview("Expanded", as: .dynamicIsland(.expanded), using: previewAttributes) {
    LocalMLXLiveActivityWidget()
} contentStates: {
    GenerationState(phase: .generating, generatedCharacters: 842, tokensPerSecond: 31.4, conversationTitle: "Bread recipe")
}

#Preview("Compact", as: .dynamicIsland(.compact), using: previewAttributes) {
    LocalMLXLiveActivityWidget()
} contentStates: {
    GenerationState(phase: .generating, generatedCharacters: 842, tokensPerSecond: 31.4, conversationTitle: "Bread recipe")
}

#Preview("Lock Screen", as: .content, using: previewAttributes) {
    LocalMLXLiveActivityWidget()
} contentStates: {
    GenerationState(phase: .generating, generatedCharacters: 842, tokensPerSecond: 31.4, conversationTitle: "Bread recipe")
}
#endif
#endif
