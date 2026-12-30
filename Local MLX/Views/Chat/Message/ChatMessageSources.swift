import SwiftUI

/// The document excerpts a reply was written from.
struct ChatMessageSources: View {
    let citations: [DocumentTextSegment]

    @State private var isExpanded = false
    @State private var selectedCitation: DocumentTextSegment?

    var body: some View {
        ChatMessageDisclosure(
            title: Text("Sources"),
            symbol: "text.book.closed",
            isExpanded: $isExpanded
        ) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(citations) { citation in
                    Button {
                        selectedCitation = citation
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "doc.text.magnifyingglass")
                            Text(citation.source.displayLabel)
                                .foregroundStyle(LocalMLXTheme.Ink.primary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer(minLength: 4)
                            Image(systemName: "arrow.up.right.square")
                        }
                        .font(LocalMLXTheme.Typography.metadata)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .localMLXTouchTarget()
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .help("Show source excerpt")
                    .accessibilityHint("Show source excerpt")
                }
            }
        }
        .sheet(item: $selectedCitation) { citation in
            DocumentCitationDetailSheet(segment: citation)
        }
    }
}

struct DocumentCitationDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let segment: DocumentTextSegment

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label(segment.source.displayLabel, systemImage: "doc.text.magnifyingglass")
                        .font(.headline)
                        .textSelection(.enabled)
                    Text("This excerpt is stored locally. The original file is not copied into Local MLX.")
                        .font(.callout)
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    Text(segment.text)
                        .font(.body)
                        .lineSpacing(4)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(24)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .localizedNavigationTitle("Source Excerpt")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
#if os(macOS)
        .frame(minWidth: 440, minHeight: 340)
#endif
    }
}

/// The files attached to a message.
struct ChatMessageAttachments: View {
    let attachments: [DocumentAttachment]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 7) {
                ForEach(attachments) { attachment in
                    Label(attachment.fileName, systemImage: "paperclip")
                        .font(LocalMLXTheme.Typography.metadata)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(LocalMLXTheme.Surface.card, in: Capsule())
                        .overlay { Capsule().strokeBorder(LocalMLXTheme.hairline) }
                        .help(attachment.fileName)
                }
            }
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(LocalMLXTheme.Ink.secondary)
    }
}
