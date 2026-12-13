import SwiftUI
import UniformTypeIdentifiers

/// File importer and removable chips for the documents selected for the next local prompt.
struct DocumentAttachmentPicker: View {
    let attachments: [DocumentAttachment]
    let isEnabled: Bool
    let onPick: ([URL]) -> Void
    let onRemove: (UUID) -> Void
    let onImportFailure: (String) -> Void

    @State private var isPresentingImporter = false

    init(
        attachments: [DocumentAttachment],
        isEnabled: Bool = true,
        onPick: @escaping ([URL]) -> Void,
        onRemove: @escaping (UUID) -> Void,
        onImportFailure: @escaping (String) -> Void = { _ in }
    ) {
        self.attachments = attachments
        self.isEnabled = isEnabled
        self.onPick = onPick
        self.onRemove = onRemove
        self.onImportFailure = onImportFailure
    }

    var body: some View {
        HStack(spacing: 10) {
            Button {
                isPresentingImporter = true
            } label: {
                Label("Attach", systemImage: "paperclip")
                    .labelStyle(.iconOnly)
                    .frame(width: 34, height: 34)
                    .background(LocalMLXTheme.accentWash, in: Circle())
                    .foregroundStyle(LocalMLXTheme.accent)
            }
            .buttonStyle(.borderless)
            .disabled(!isEnabled)
            .accessibilityLabel("Attach Documents")
            .accessibilityHint("Choose PDFs, images, text, Markdown, or CSV files.")

            if !attachments.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(attachments) { attachment in
                            attachmentChip(for: attachment)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }
        }
        .fileImporter(
            isPresented: $isPresentingImporter,
            allowedContentTypes: [.pdf, .image, .plainText, .markdown, .commaSeparatedText],
            allowsMultipleSelection: true,
            onCompletion: handleImport
        )
    }

    private func attachmentChip(for attachment: DocumentAttachment) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbolName(for: attachment.format))
                .accessibilityHidden(true)
            Text(attachment.fileName)
                .lineLimit(1)
                .truncationMode(.middle)

            if attachment.isTruncated {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Extracted text was truncated")
            }

            Button {
                onRemove(attachment.id)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .accessibilityLabel("Remove \(attachment.fileName)")
        }
        .font(.caption)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(LocalMLXTheme.surface, in: Capsule())
        .overlay {
            Capsule().strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
        }
    }

    private func symbolName(for format: DocumentAttachmentFormat) -> String {
        switch format {
        case .pdf: "doc.text"
        case .image: "photo"
        case .plainText, .markdown, .csv: "doc.plaintext"
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            if !urls.isEmpty { onPick(urls) }
        case .failure(let error):
            onImportFailure(error.localizedDescription)
        }
    }
}
