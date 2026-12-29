import SwiftUI

/// A file or image waiting to be sent, with its remove button.
struct ComposerAttachmentChip: View {
    let attachment: DocumentAttachment
    let isEnabled: Bool
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: LocalMLXTheme.Spacing.sm) {
            preview
            Text(attachment.fileName)
                .lineLimit(1)
                .truncationMode(.middle)
            if attachment.isTruncated {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(LocalMLXTheme.warningTint)
                    .accessibilityLabel("Text truncated to local limit")
            }
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .padding(15)
                    .contentShape(Rectangle())
                    .padding(-15)
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .accessibilityLabel("Remove \(attachment.fileName)")
        }
        .font(.caption)
        .foregroundStyle(LocalMLXTheme.Ink.primary)
        .padding(.leading, LocalMLXTheme.Spacing.xs)
        .padding(.trailing, LocalMLXTheme.Spacing.sm)
        .padding(.vertical, LocalMLXTheme.Spacing.xs)
        .background(
            LocalMLXTheme.Surface.well,
            in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous)
        )
    }

    @ViewBuilder
    private var preview: some View {
        if attachment.format == .image, let data = attachment.imageData {
            AttachmentThumbnailView(
                attachmentID: attachment.id,
                imageData: data,
                fallbackSymbol: attachment.format.symbolName
            )
        } else {
            Image(systemName: attachment.format.symbolName)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .frame(minWidth: 28, minHeight: 28)
                .accessibilityHidden(true)
        }
    }
}
