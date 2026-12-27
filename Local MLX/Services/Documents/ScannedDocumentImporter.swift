import CoreGraphics
import Foundation
import ImageIO

/// Turns scanned pages into an attachment through the regular extractor, which reads them with OCR.
/// The pages go into a temporary PDF that is removed before returning.
nonisolated struct ScannedDocumentImporter: Sendable {
    var extractor = LocalDocumentExtractor()
    var directory = FileManager.default.temporaryDirectory

    /// One page past the extractor's limit is enough for it to report the scan as truncated.
    var maximumPageCount: Int {
        extractor.limits.maximumPDFPageCount + 1
    }

    /// - Parameter pages: One JPEG per page, in order.
    @concurrent
    func attachment(fromJPEGPages pages: [Data]) async throws -> DocumentAttachment {
        let url = directory.appendingPathComponent("Scan-\(UUID().uuidString.prefix(4)).pdf", isDirectory: false)
        defer { try? FileManager.default.removeItem(at: url) }
        try writePDF(fromJPEGPages: pages, to: url)
        try Task.checkCancellation()
        do {
            return try await extractor.extract(from: url)
        } catch LocalDocumentExtractionError.noTextFound {
            throw ScannedDocumentError.noText
        }
    }

    func writePDF(fromJPEGPages pages: [Data], to url: URL) throws {
        guard !pages.isEmpty, let context = CGContext(url as CFURL, mediaBox: nil, nil) else {
            throw ScannedDocumentError.unreadablePages
        }
        defer { context.closePDF() }
        for data in pages.prefix(maximumPageCount) {
            try Task.checkCancellation()
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
            else {
                throw ScannedDocumentError.unreadablePages
            }
            var box = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            context.beginPage(mediaBox: &box)
            context.draw(image, in: box)
            context.endPage()
        }
    }
}

nonisolated enum ScannedDocumentError: Error, LocalizedError, Equatable, Sendable {
    case unreadablePages
    case noText

    var errorDescription: String? {
        switch self {
        case .unreadablePages:
            localizedString("The scanned pages could not be read.")
        case .noText:
            localizedString("No readable text was found in the scan. Try again with more light and the page flat.")
        }
    }
}
