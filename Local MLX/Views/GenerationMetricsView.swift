import SwiftUI

struct GenerationMetricsView: View {
    let metrics: GenerationMetrics

    @Environment(\.locale) private var locale
    @State private var isExpanded = false

    private var totalElapsedTime: TimeInterval? {
        guard let firstOutput = metrics.timeToFirstToken else { return nil }
        guard let outputDuration = metrics.generationDuration else { return firstOutput }
        return firstOutput + outputDuration
    }

    var body: some View {
        Button {
            isExpanded.toggle()
        } label: {
            summary
                .font(LocalMLXTheme.Typography.readout)
                .foregroundStyle(LocalMLXTheme.Ink.tertiary)
                .lineLimit(1)
                .padding(.vertical, 4)
                .localMLXTouchTarget()
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Show measured response timing and token counts.")
        .popover(isPresented: $isExpanded) {
            // Scrolls only when large text makes the rows taller than the screen.
            ViewThatFits(in: .vertical) {
                details
                ScrollView { details }
            }
            .presentationCompactAdaptation(.popover)
        }
    }

    private var summary: some View {
        HStack(spacing: 6) {
            if let count = metrics.generatedTokenCount {
                Text(metrics.usesEstimatedTokenCount ? "~\(count.formatted(.number.locale(locale))) tok" : "\(count.formatted(.number.locale(locale))) tok")
            }

            if let totalElapsedTime {
                Text("·")
                Text(duration(totalElapsedTime))
            }

            if let tokensPerSecond = metrics.tokensPerSecond {
                Text("·")
                Text("\(number(tokensPerSecond, fractionDigits: 1)) tok/s")
            } else if let timeToFirstToken = metrics.timeToFirstToken, metrics.generatedTokenCount == nil {
                Text("First output in \(duration(timeToFirstToken))")
            }
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let timeToFirstToken = metrics.timeToFirstToken {
                detailRow(label: "First visible token", value: duration(timeToFirstToken))
            }
            if let count = metrics.generatedTokenCount {
                detailRow(
                    label: metrics.usesEstimatedTokenCount ? "Approximate output tokens" : "Output tokens",
                    value: count.formatted(.number.locale(locale))
                )
            }
            if let reasoningTokens = metrics.reasoningTokenCount, reasoningTokens > 0 {
                detailRow(label: "Reasoning tokens", value: reasoningTokens.formatted(.number.locale(locale)))
            }
            if let generationDuration = metrics.generationDuration {
                detailRow(label: "Generation time", value: duration(generationDuration))
            }
            if let tokensPerSecond = metrics.tokensPerSecond {
                detailRow(label: "Output speed", value: "\(number(tokensPerSecond, fractionDigits: 1)) tok/s")
            }
            if let promptTokens = metrics.promptTokenCount {
                detailRow(label: "Prefilled prompt tokens", value: promptTokens.formatted(.number.locale(locale)))
            }
            if let cachedPromptTokens = metrics.cachedPromptTokenCount, cachedPromptTokens > 0 {
                detailRow(label: "Reused KV-cache tokens", value: cachedPromptTokens.formatted(.number.locale(locale)))
            }
            if let promptSpeed = metrics.promptTokensPerSecond {
                detailRow(label: "Prompt prefill speed", value: "\(number(promptSpeed, fractionDigits: 1)) tok/s")
            }
            if let peakMemory = metrics.peakMemoryBytes, peakMemory > 0 {
                detailRow(
                    label: "Peak GPU memory",
                    value: formattedBytes(Int64(peakMemory), style: .memory)
                )
            }
            if let acceptance = metrics.speculativeAcceptanceRate {
                detailRow(
                    label: "Speculative acceptance",
                    value: acceptance.formatted(.percent.precision(.fractionLength(0)).locale(locale))
                )
            }
            if metrics.usesEstimatedTokenCount {
                Label("Output token count is estimated by the model tokenizer.", systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
        }
        .padding(LocalMLXTheme.Spacing.lg)
        .frame(width: 300, alignment: .leading)
    }

    private func detailRow(label: LocalizedStringKey, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
            Spacer(minLength: 8)
            Text(value)
                .foregroundStyle(LocalMLXTheme.Ink.primary)
                .monospacedDigit()
        }
        .font(.caption)
    }

    private func duration(_ value: TimeInterval) -> String {
        "\(number(value, fractionDigits: value < 10 ? 2 : 1)) s"
    }

    private func number(_ value: Double, fractionDigits: Int) -> String {
        value.formatted(
            .number
                .precision(.fractionLength(fractionDigits))
                .locale(locale)
        )
    }
}
