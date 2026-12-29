import SwiftUI

struct MarkdownArtifactPreviewRequest: Identifiable, Equatable {
    let id = UUID()
    let language: String
    let code: String
}

private final class MarkdownParseCache {
    var parser = IncrementalMarkdownParser()
}

struct MarkdownMessageView: View {
    let text: String
    var isStreaming: Bool = false
    var onPreviewArtifact: ((MarkdownArtifactPreviewRequest) -> Void)? = nil

    /// Remembers the finished part of the reply, so a long one is not parsed again for every chunk.
    @State private var cache = MarkdownParseCache()

    var body: some View {
        let blocks = cache.parser.blocks(for: text)
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            if blocks.isEmpty && !text.isEmpty {
                inlineMarkdownText(text)
            } else {
                ForEach(Array(blocks.enumerated()), id: \.element.id) { index, block in
                    let isTailStreaming = isStreaming && index == blocks.count - 1
                    switch block {
                    case .text(_, let content):
                        inlineMarkdownText(content)
                    case .heading(_, let level, let content):
                        headingView(level: level, content: content)
                    case .blockquote(_, let content):
                        blockquoteView(content: content)
                    case .bulletList(_, let ordered, let items):
                        listView(ordered: ordered, items: items)
                    case .divider:
                        Divider()
                            .overlay(LocalMLXTheme.outline)
                            .padding(.vertical, 4)
                    case .mathBlock(_, let latex):
                        mathBlockView(latex: latex)
                    case .code(_, let language, let code, let isClosed):
                        MarkdownCodeBlockView(
                            language: language,
                            code: code,
                            deferHighlighting: isTailStreaming && !isClosed && code.count > 400,
                            onPreviewArtifact: onPreviewArtifact
                        )
                        .equatable()
                    case .table(_, let headers, let alignments, let rows):
                        MarkdownTableView(headers: headers, alignments: alignments, rows: rows)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func headingView(level: Int, content: String) -> some View {
        let font: Font = switch level {
        case 1: .title2.weight(.bold)
        case 2: .title3.weight(.semibold)
        case 3: .headline
        default: .subheadline.weight(.semibold)
        }
        InlineMarkdownText(source: content)
            .font(font)
            .padding(.top, level <= 2 ? 6 : 2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func blockquoteView(content: String) -> some View {
        InlineMarkdownText(source: content)
            .font(.body)
            .foregroundStyle(LocalMLXTheme.Ink.secondary)
            .lineSpacing(5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, LocalMLXTheme.Spacing.md + 3)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(LocalMLXTheme.GaugeColor.outline)
                    .frame(width: 3)
            }
    }

    private func listView(ordered: Bool, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(ordered ? "\(index + 1)." : "•")
                        .font(.body.monospacedDigit())
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                        .frame(minWidth: ordered ? 20 : 12, alignment: .trailing)
                    InlineMarkdownText(source: item)
                        .font(.body)
                        .lineSpacing(5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func mathBlockView(latex: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Formula", systemImage: "function")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                Spacer()
                Button {
                    LocalMLXClipboard.copy(latex)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                        .localMLXTouchTarget()
                }
                .buttonStyle(.borderless)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .help("Copy LaTeX")
                .accessibilityLabel("Copy LaTeX")
            }
            ScrollView(.horizontal) {
                Text(latex)
                    .font(.system(.callout, design: .serif))
                    .italic()
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 4)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(LocalMLXTheme.Surface.well, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous))
        .environment(\.layoutDirection, .leftToRight)
    }

    private func inlineMarkdownText(_ source: String) -> some View {
        InlineMarkdownText(source: source)
            .font(.body)
            .lineSpacing(5)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Inline Markdown as a view of its own, so SwiftUI only parses a block again when its text changes.
/// While a reply streams, this leaves the finished blocks alone.
struct InlineMarkdownText: View {
    let source: String

    var body: some View {
        if let attributed = try? AttributedString(
            markdown: source,
            options: AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace
            )
        ) {
            Text(attributed)
        } else {
            Text(source)
        }
    }
}
