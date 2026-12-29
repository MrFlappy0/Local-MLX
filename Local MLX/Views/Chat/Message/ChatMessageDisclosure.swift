import SwiftUI

/// A secondary part of a reply: one quiet line, and once open its content behind a thin rule.
struct ChatMessageDisclosure<Content: View>: View {
    let title: Text
    let symbol: String
    var detail: Text?
    /// Stays visible when the content is folded.
    var caption: Text?
    var isPulsing = false
    @Binding var isExpanded: Bool
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.xs) {
            Button {
                withAnimation(LocalMLXTheme.Motion.resolved(LocalMLXTheme.Motion.quick, reduceMotion: reduceMotion)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: symbol)
                        .symbolEffect(.pulse, isActive: isPulsing && !reduceMotion)
                        .accessibilityHidden(true)
                    title
                        .fontWeight(.medium)
                        .lineLimit(1)
                    if let detail {
                        detail
                            .font(LocalMLXTheme.Typography.readout)
                            .lineLimit(1)
                    }
                    Image(systemName: "chevron.down")
                        .imageScale(.small)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .font(.footnote)
                .localMLXTouchTarget()
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))

            if let caption {
                caption
                    .font(LocalMLXTheme.Typography.metadata)
                    .lineLimit(2)
                    .textSelection(.enabled)
            }

            if isExpanded {
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, LocalMLXTheme.Spacing.md + 2)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(LocalMLXTheme.hairline)
                            .frame(width: 2)
                    }
                    .padding(.top, LocalMLXTheme.Spacing.xs)
            }
        }
        .foregroundStyle(LocalMLXTheme.Ink.secondary)
    }
}

/// The raw result of a tool call, folded by default.
struct ChatToolCardDisclosure: View {
    let title: Text
    let symbol: String
    let payload: String

    @State private var isExpanded = false

    var body: some View {
        ChatMessageDisclosure(title: title, symbol: symbol, isExpanded: $isExpanded) {
            Text(payload)
                .font(LocalMLXTheme.Typography.code)
                .textSelection(.enabled)
        }
    }
}

/// The model's reasoning. It never opens by itself.
struct ChatReasoningDisclosure: View {
    let reasoning: String
    let tokenCount: Int
    let isThinking: Bool
    let isGenerating: Bool
    let onPreviewArtifact: (MarkdownArtifactPreviewRequest) -> Void
    @Binding var isExpanded: Bool

    var body: some View {
        ChatMessageDisclosure(
            title: isThinking ? Text("Thinking…") : Text("Reasoning"),
            symbol: isThinking ? "sparkles" : "brain",
            detail: !isThinking && tokenCount > 0 ? Text("\(tokenCount) tokens") : nil,
            isPulsing: isThinking,
            isExpanded: $isExpanded
        ) {
            MarkdownMessageView(text: reasoning, isStreaming: isGenerating, onPreviewArtifact: onPreviewArtifact)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
        }
    }
}
