import SwiftUI

struct MarkdownCodeBlockView: View, Equatable {
    let language: String?
    let code: String
    let deferHighlighting: Bool
    let onPreviewArtifact: ((MarkdownArtifactPreviewRequest) -> Void)?

    @State private var copied = false

    /// Keeps finished blocks from being highlighted again for every chunk of the reply.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.language == rhs.language
            && lhs.code == rhs.code
            && lhs.deferHighlighting == rhs.deferHighlighting
    }

    private var normalizedLanguage: String? {
        language?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var supportsArtifactPreview: Bool {
        guard let lang = normalizedLanguage else { return false }
        return ["html", "htm", "svg", "mermaid"].contains(lang) && !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        let lineCount = code.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).count

        VStack(alignment: .leading, spacing: 0) {
            header
            Rectangle()
                .fill(LocalMLXTheme.hairline)
                .frame(height: 1)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    if lineCount >= 3 {
                        Text((1...lineCount).map(String.init).joined(separator: "\n"))
                            .foregroundStyle(LocalMLXTheme.Ink.tertiary)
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
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.system(.callout, design: .monospaced))
                .lineSpacing(3)
                .padding(LocalMLXTheme.Spacing.md)
            }
            .scrollIndicators(.hidden)
        }
        .background(LocalMLXTheme.Surface.well, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous))
        // Code, tables and formulas read left to right in every language.
        .environment(\.layoutDirection, .leftToRight)
    }

    private var header: some View {
        HStack(spacing: LocalMLXTheme.Spacing.md) {
            Group {
                if let language, !language.isEmpty {
                    Label(language, systemImage: "chevron.left.forwardslash.chevron.right")
                } else {
                    Label("Code", systemImage: "chevron.left.forwardslash.chevron.right")
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(LocalMLXTheme.Ink.secondary)
            .textCase(.lowercase)

            Spacer()

            if supportsArtifactPreview, let onPreviewArtifact, let lang = normalizedLanguage {
                Button {
                    onPreviewArtifact(MarkdownArtifactPreviewRequest(language: lang, code: code))
                } label: {
                    Label("Preview", systemImage: "eye")
                        .font(.caption.weight(.medium))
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
                Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .font(.caption.weight(.medium))
                    .localMLXTouchTarget()
            }
            .buttonStyle(.borderless)
            .foregroundStyle(copied ? LocalMLXTheme.accent : LocalMLXTheme.Ink.secondary)
            .accessibilityLabel("Copy code")
        }
        .padding(.horizontal, LocalMLXTheme.Spacing.md)
        .padding(.vertical, LocalMLXTheme.Spacing.sm)
    }
}
