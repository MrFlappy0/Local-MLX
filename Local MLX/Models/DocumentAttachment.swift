import Foundation

/// A locally extracted document that can be included in a chat prompt.
nonisolated struct DocumentAttachment: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let fileName: String
    let format: DocumentAttachmentFormat
    let segments: [DocumentTextSegment]
    let isTruncated: Bool
    /// A compact local JPEG used by vision models. Older history entries decode with `nil`.
    var imageData: Data?

    init(
        id: UUID,
        fileName: String,
        format: DocumentAttachmentFormat,
        segments: [DocumentTextSegment],
        isTruncated: Bool,
        imageData: Data? = nil
    ) {
        self.id = id
        self.fileName = fileName
        self.format = format
        self.segments = segments
        self.isTruncated = isTruncated
        self.imageData = imageData
    }

    var extractedText: String {
        segments.map(\.text).joined(separator: "\n\n")
    }

    /// Text with source labels preserved so model answers can refer to pages, lines, or OCR regions.
    var promptContext: String {
        let content = segments.map { segment in
            "[Source: \(segment.source.label)]\n\(segment.text)"
        }
        .joined(separator: "\n\n")
        guard isTruncated else { return content }
        return "[Attachment: \(fileName) — excerpt truncated at local extraction limits]\n\(content)"
    }
}

nonisolated enum DocumentAttachmentFormat: String, Codable, Equatable, Sendable {
    case pdf
    case image
    case plainText
    case markdown
    case csv
}

nonisolated struct DocumentTextSegment: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let text: String
    let source: DocumentSourceReference

    init(id: UUID = UUID(), text: String, source: DocumentSourceReference) {
        self.id = id
        self.text = text
        self.source = source
    }
}

/// Describes where extracted text came from without retaining the user's original URL.
nonisolated struct DocumentSourceReference: Codable, Equatable, Sendable {
    let fileName: String
    let pageNumber: Int?
    let lineStart: Int?
    let lineEnd: Int?
    let imageRegion: DocumentOCRRegion?

    /// Sent to the model inside prompts, so it does not follow the interface language.
    var label: String { label(locale: .current) }

    /// The same reference, in the interface language, for display.
    var displayLabel: String { label(locale: AppLanguage.locale) }

    private func label(locale: Locale) -> String {
        var details = [fileName]
        if let pageNumber {
            details.append(localizedString("page \(pageNumber)", locale: locale))
        } else if let lineStart, let lineEnd {
            details.append(localizedString("lines \(lineStart)–\(lineEnd)", locale: locale))
        } else if let imageRegion {
            details.append(localizedString("OCR region \(imageRegion.index)", locale: locale))
        }
        var scalars = String.UnicodeScalarView()
        for scalar in details.joined(separator: ", ").unicodeScalars {
            scalars.append(CharacterSet.controlCharacters.contains(scalar) ? " " : scalar)
        }
        let normalized = String(scalars)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        return String(normalized.prefix(160))
    }
}

/// Vision's normalized bounding box, with the origin at the lower-left corner.
nonisolated struct DocumentOCRRegion: Codable, Equatable, Sendable {
    let index: Int
    let x: Double
    let y: Double
    let width: Double
    let height: Double
}
