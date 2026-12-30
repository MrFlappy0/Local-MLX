import SwiftUI

/// The one line shown before the first token of a reply.
struct ChatReplyStatus: View {
    var isSummarizing = false
    var isSearchingWeb = false
    /// Already rounded to whole percents by the transcript.
    var prefillProgress: Double?

    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
            if let prefillProgress {
                Text("Prefilling prompt")
                Text(verbatim: prefillProgress.formatted(.percent.precision(.fractionLength(0)).locale(locale)))
                    .font(LocalMLXTheme.Typography.readout)
            } else {
                Text(isSummarizing ? "Summarizing earlier messages…" : isSearchingWeb ? "Searching the web…" : "Generating response")
            }
        }
        .font(.callout)
        .foregroundStyle(LocalMLXTheme.Ink.secondary)
        .accessibilityElement(children: .combine)
    }
}

/// A quiet model attribution above the reply, in place of an avatar badge.
struct ChatMessageModelName: View {
    let modelName: String

    var body: some View {
        HStack(spacing: 7) {
            ModelFamilyIcon(repositoryID: modelName, size: 18)
            Text(ContentPolicy.shortModelName(modelName, dropsChatSuffix: false))
                .font(LocalMLXTheme.Typography.metadata.weight(.medium))
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        // The full name keeps the quantization, which tells two builds apart.
        .help(modelName)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Model: \(modelName)"))
    }
}
