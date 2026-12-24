import SwiftUI

struct MarkdownArtifactPreviewRequest: Identifiable, Equatable {
    let id = UUID()
    let language: String
    let code: String
}

struct MarkdownMessageView: View {
    let text: String
    var isStreaming: Bool = false
    var onPreviewArtifact: ((MarkdownArtifactPreviewRequest) -> Void)? = nil

    @State private var asyncBlocks: [MarkdownBlock] = []
    @State private var asyncParsedText: String = ""

    private var activeBlocks: [MarkdownBlock] {
        if text.count <= 1_200 {
            return MarkdownBlockParser.parse(text)
        }
        return asyncBlocks
    }

    private var trailingUnparsedText: String {
        guard text.count > 1_200,
              !asyncParsedText.isEmpty,
              text.count > asyncParsedText.count,
              text.hasPrefix(asyncParsedText)
        else { return "" }
        return String(text.dropFirst(asyncParsedText.count))
    }

    var body: some View {
        let blocks = activeBlocks
        let trailing = trailingUnparsedText
        VStack(alignment: .leading, spacing: 10) {
            if blocks.isEmpty && !text.isEmpty {
                // Long text is still being parsed off the main actor: show it as is,
                // rather than parsing all of it here only to discard the result.
                if text.count > 1_200 {
                    Text(text)
                        .font(.body)
                        .lineSpacing(4.5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    inlineMarkdownText(text)
                }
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
                    case .table(_, let headers, let alignments, let rows):
                        MarkdownTableView(headers: headers, alignments: alignments, rows: rows)
                    }
                }
                if !trailing.isEmpty {
                    inlineMarkdownText(trailing)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: text) {
            guard text.count > 1_200 else {
                asyncBlocks = []
                asyncParsedText = ""
                return
            }
            if isStreaming && !asyncBlocks.isEmpty && (text.count - asyncParsedText.count) < 80 {
                try? await Task.sleep(for: .milliseconds(80))
                guard !Task.isCancelled else { return }
            }
            let snapshot = text
            let parsed = await Task.detached(priority: .userInitiated) {
                MarkdownBlockParser.parse(snapshot)
            }.value
            // A newer chunk cancels this task; still publish the progress so long replies keep rendering.
            guard !Task.isCancelled || (isStreaming && snapshot.count > asyncParsedText.count) else { return }
            asyncBlocks = parsed
            asyncParsedText = snapshot
        }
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
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(LocalMLXTheme.accent.opacity(0.65))
                .frame(width: 3)
            InlineMarkdownText(source: content)
                .font(.body)
                .foregroundStyle(.secondary)
                .lineSpacing(4)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 10)
        .background(LocalMLXTheme.subtleFill, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.small, style: .continuous))
    }

    private func listView(ordered: Bool, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(ordered ? "\(index + 1)." : "•")
                        .font(.body.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(minWidth: ordered ? 20 : 12, alignment: .trailing)
                    InlineMarkdownText(source: item)
                        .font(.body)
                        .lineSpacing(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func mathBlockView(latex: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Formula", systemImage: "function")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    LocalMLXClipboard.copy(latex)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption2)
                        .localMLXTouchTarget()
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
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
        .background(LocalMLXTheme.subtleFill, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous)
                .strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func inlineMarkdownText(_ source: String) -> some View {
        InlineMarkdownText(source: source)
            .font(.body)
            .lineSpacing(4.5)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Inline Markdown as a view of its own, so SwiftUI only parses a block again when its text changes.
/// While a reply streams, this leaves the finished blocks alone.
private struct InlineMarkdownText: View {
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

private struct MarkdownCodeBlockView: View {
    let language: String?
    let code: String
    let deferHighlighting: Bool
    let onPreviewArtifact: ((MarkdownArtifactPreviewRequest) -> Void)?

    @State private var copied = false

    private var normalizedLanguage: String? {
        language?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var supportsArtifactPreview: Bool {
        guard let lang = normalizedLanguage else { return false }
        return ["html", "htm", "svg", "mermaid"].contains(lang) && !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var lines: [Substring] {
        code.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Group {
                    if let language, !language.isEmpty {
                        Label(language, systemImage: "chevron.left.forwardslash.chevron.right")
                    } else {
                        Label("Code", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.lowercase)

                Spacer()

                if supportsArtifactPreview, let onPreviewArtifact, let lang = normalizedLanguage {
                    Button {
                        onPreviewArtifact(MarkdownArtifactPreviewRequest(language: lang, code: code))
                    } label: {
                        Label("Preview", systemImage: "eye")
                            .font(.caption2.weight(.medium))
                            .localMLXTouchTarget()
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(LocalMLXTheme.accent)
                    .help("Preview local artifact")
                    .accessibilityHint("Preview local artifact")
                }

                Button {
                    LocalMLXClipboard.copy(code)
                    copied = true
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.5))
                        copied = false
                    }
                } label: {
                    Label(
                        copied ? "Copied" : "Copy",
                        systemImage: copied ? "checkmark" : "doc.on.doc"
                    )
                    .font(.caption2.weight(.medium))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(copied ? LocalMLXTheme.accent : .secondary)
                .accessibilityLabel("Copy code")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.primary.opacity(0.04))

            Divider()
                .overlay(LocalMLXTheme.outline)

            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    if lines.count >= 3 {
                        Text((1...lines.count).map(String.init).joined(separator: "\n"))
                            .font(.system(.callout, design: .monospaced))
                            .lineSpacing(3)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                            .accessibilityHidden(true)
                    }

                    Group {
                        if deferHighlighting {
                            Text(code)
                        } else {
                            Text(MarkdownSyntaxHighlighter.highlight(code, language: language))
                        }
                    }
                    .font(.system(.callout, design: .monospaced))
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(12)
            }
            .scrollIndicators(.hidden)
        }
        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.medium, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.medium, style: .continuous)
                .strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
        }
        // Code, tables and formulas read left to right in every language.
        .environment(\.layoutDirection, .leftToRight)
    }
}

private struct MarkdownTableView: View {
    let headers: [String]
    let alignments: [MarkdownTableAlignment]
    let rows: [[String]]

    var body: some View {
        ScrollView(.horizontal) {
            Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    ForEach(Array(headers.enumerated()), id: \.offset) { columnIndex, header in
                        cellText(header, isHeader: true, alignment: alignment(for: columnIndex))
                            .background(Color.primary.opacity(0.055))
                    }
                }

                ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                    Divider()
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { columnIndex, value in
                            cellText(value, isHeader: false, alignment: alignment(for: columnIndex))
                                .background(rowIndex.isMultiple(of: 2) ? Color.clear : Color.primary.opacity(0.02))
                        }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .background(Color.primary.opacity(0.02), in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.medium, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.medium, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.medium, style: .continuous)
                .strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
        }
        // Code, tables and formulas read left to right in every language.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func alignment(for columnIndex: Int) -> Alignment {
        guard columnIndex < alignments.count else { return .leading }
        switch alignments[columnIndex] {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    private func cellText(_ raw: String, isHeader: Bool, alignment: Alignment) -> some View {
        InlineMarkdownText(source: raw)
            .font(isHeader ? .callout.weight(.semibold) : .callout)
            .textSelection(.enabled)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minWidth: 96, maxWidth: .infinity, alignment: alignment)
    }
}
