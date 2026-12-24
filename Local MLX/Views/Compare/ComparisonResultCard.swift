import SwiftUI

/// One model's answer with its speed, status and error.
struct ComparisonResultCard: View {
    let title: String
    let slot: String
    let result: ComparisonSlotResult
    let isFaster: Bool
    let onRetry: (() -> Void)?
    let onContinueInChat: (() -> Void)?

    @Environment(\.locale) private var locale
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            if let metrics = result.metrics {
                metricsSummary(metrics)
            } else if !result.statusText.isEmpty {
                Text(result.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            response

            if !result.isRunning, !result.text.isEmpty {
                answerActions
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
        .localMLXSurface(cornerRadius: LocalMLXTheme.cardCornerRadius)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(slot)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(LocalMLXTheme.accent)
                .frame(width: 24, height: 24)
                .background(LocalMLXTheme.accentWash, in: Circle())

            Text(title)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer()

            if isFaster {
                LocalMLXStatusPill(
                    title: "Faster",
                    symbol: "bolt.fill",
                    tint: LocalMLXTheme.successTint
                )
            } else if result.isRunning {
                ProgressView()
                    .controlSize(.small)
            }
        }
    }

    @ViewBuilder
    private var response: some View {
        if let errorMessage = result.errorMessage {
            LocalMLXInlineNotice(
                tone: .warning,
                message: errorMessage,
                actionTitle: onRetry == nil ? nil : "Retry",
                onAction: onRetry
            )
        } else if result.text.isEmpty && result.reasoning.isEmpty {
            Text(result.isRunning ? "Generating…" : "Run a prompt above to compare output and speed.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if !result.reasoning.isEmpty {
                    DisclosureGroup("Thinking") {
                        MarkdownMessageView(text: result.reasoning, isStreaming: result.isRunning)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                }
                if !result.text.isEmpty {
                    MarkdownMessageView(text: result.text, isStreaming: result.isRunning)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var answerActions: some View {
        LocalMLXFlowLayout(spacing: LocalMLXTheme.Spacing.md, lineSpacing: LocalMLXTheme.Spacing.sm) {
            Button {
                LocalMLXClipboard.copy(result.text)
                copied = true
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.5))
                    copied = false
                }
            } label: {
                Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .localMLXTouchTarget()
            }
            if let onContinueInChat {
                Button(action: onContinueInChat) {
                    Label("Continue in Chat", systemImage: "bubble.left.and.text.bubble.right")
                        .localMLXTouchTarget()
                }
            }
        }
        .buttonStyle(.borderless)
        .font(.callout)
    }

    /// One headline number (speed) with the supporting figures in a quiet caption line.
    private func metricsSummary(_ metrics: GenerationMetrics) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            if let tps = metrics.tokensPerSecond {
                VStack(alignment: .leading, spacing: 0) {
                    Text(tps.formatted(.number.precision(.fractionLength(1)).locale(locale)))
                        .font(.title2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(LocalMLXTheme.accent)
                    Text("tok/s")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }

            LocalMLXFlowLayout(spacing: 12, lineSpacing: 4) {
                if let ttft = metrics.timeToFirstToken {
                    Text("TTFT \(ttft.formatted(.number.precision(.fractionLength(2)).locale(locale))) s")
                }
                if let count = metrics.generatedTokenCount {
                    Text("\(count) tok")
                }
                if let peak = metrics.peakMemoryBytes ?? result.peakMemoryBytes {
                    Text(formattedBytes(Int64(peak), style: .memory))
                }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)

            Spacer(minLength: 0)

            Image(systemName: metrics.usesEstimatedTokenCount ? "sparkles" : "checkmark.seal")
                .font(.caption)
                .foregroundStyle(metrics.usesEstimatedTokenCount ? LocalMLXTheme.warningTint : .secondary)
                .help(metrics.usesEstimatedTokenCount
                    ? localizedString("Estimated", locale: locale)
                    : localizedString("Measured", locale: locale))
                .accessibilityLabel(metrics.usesEstimatedTokenCount
                    ? localizedString("Estimated", locale: locale)
                    : localizedString("Measured", locale: locale))
        }
    }
}
