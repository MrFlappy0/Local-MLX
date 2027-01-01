import SwiftUI

/// Whether a document is ready to be searched, in words, with a line while it is being read.
struct DocumentIndexStateView: View {
    let status: DocumentIndexStatus

    var body: some View {
        if status.isIndexing {
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.xs) {
                Text("Indexing passages: \(status.total - status.pending) of \(status.total)")
                    .font(.caption)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                ProgressView(value: Double(status.total - status.pending), total: Double(status.total))
                    .frame(maxWidth: 220)
                    .accessibilityHidden(true)
            }
        } else if status.total == 0 {
            state("No text to search", symbol: "exclamationmark.circle", tint: LocalMLXTheme.warningTint)
        } else if !status.isWordsOnly {
            state("Ready", symbol: "checkmark.circle.fill", tint: LocalMLXTheme.successTint)
        } else if status.byMeaning == 0 {
            state("Ready, searched by words only", symbol: "checkmark.circle", tint: LocalMLXTheme.Ink.secondary)
        } else {
            state("Ready, partly searched by words only", symbol: "checkmark.circle", tint: LocalMLXTheme.Ink.secondary)
        }
    }

    private func state(_ title: LocalizedStringKey, symbol: String, tint: Color) -> some View {
        Label(title, systemImage: symbol)
            .font(.caption)
            .foregroundStyle(tint)
    }
}
