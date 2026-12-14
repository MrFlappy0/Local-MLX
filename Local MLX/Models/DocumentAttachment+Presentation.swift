import Foundation

extension DocumentAttachmentFormat {
    var symbolName: String {
        switch self {
        case .pdf:
            "doc.text"
        case .image:
            "photo"
        case .plainText, .markdown, .csv:
            "doc.plaintext"
        }
    }
}
