import SwiftUI

/// One document of a workspace: what it is and how much of it a search can read.
struct DocumentRow: View {
    let document: DocumentWorkspaceDocument
    /// Nil until the store has been asked.
    let status: DocumentIndexStatus?
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: LocalMLXTheme.Spacing.md) {
            DocumentRowIcon(symbolName: document.format.symbolName)
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.xs) {
                Text(document.fileName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                LocalMLXFlowLayout(spacing: LocalMLXTheme.Spacing.sm, lineSpacing: LocalMLXTheme.Spacing.xs) {
                    Text(verbatim: (document.fileName as NSString).pathExtension.uppercased())
                    Text("Added \(document.addedAt, format: .dateTime.month().day().year())")
                    if document.isTruncated {
                        Label("Text extraction reached its local limit", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(LocalMLXTheme.warningTint)
                    }
                }
                .font(.caption)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                if let status {
                    DocumentIndexStateView(status: status)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: LocalMLXTheme.Spacing.xs)
            Button(role: .destructive, action: onRemove) {
                Image(systemName: "trash")
                    #if os(iOS)
                    .frame(width: 44, height: 44)
                    #else
                    .frame(width: 26, height: 26)
                    #endif
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("Remove extracted text from this workspace")
            .accessibilityLabel("Remove \(document.fileName)")
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.hairline.frame(height: 1)
        }
    }
}

/// A file being read: it has no text to show yet.
struct DocumentReadingRow: View {
    let fileName: String

    var body: some View {
        HStack(spacing: LocalMLXTheme.Spacing.md) {
            DocumentRowIcon(symbolName: "doc")
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.xs) {
                Text(fileName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text("Reading…")
                    .font(.caption)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
            }
            Spacer(minLength: LocalMLXTheme.Spacing.xs)
            ProgressView()
                .controlSize(.small)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.hairline.frame(height: 1)
        }
    }
}

private struct DocumentRowIcon: View {
    let symbolName: String

    var body: some View {
        Image(systemName: symbolName)
            .foregroundStyle(LocalMLXTheme.accent)
            .frame(width: 38, height: 38)
            .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous))
            .accessibilityHidden(true)
    }
}
