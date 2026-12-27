import Foundation
import ImageIO
import PDFKit
import Vision

nonisolated struct LocalDocumentExtractionLimits: Equatable, Sendable {
    let maximumFileSizeBytes: Int
    let maximumPDFPageCount: Int
    let maximumTextCharacters: Int
    let maximumImagePixelCount: Int
    let maximumVisionImageSide: Int
    let maximumStoredImageBytes: Int

    static let `default` = LocalDocumentExtractionLimits(
        maximumFileSizeBytes: 20 * 1_024 * 1_024,
        maximumPDFPageCount: 80,
        maximumTextCharacters: 32_000,
        maximumImagePixelCount: 40_000_000,
        maximumVisionImageSide: 1_280,
        maximumStoredImageBytes: 1_000_000
    )

    init(
        maximumFileSizeBytes: Int,
        maximumPDFPageCount: Int,
        maximumTextCharacters: Int,
        maximumImagePixelCount: Int = 40_000_000,
        maximumVisionImageSide: Int = 1_280,
        maximumStoredImageBytes: Int = 1_000_000
    ) {
        self.maximumFileSizeBytes = max(1, maximumFileSizeBytes)
        self.maximumPDFPageCount = max(1, maximumPDFPageCount)
        self.maximumTextCharacters = max(1, maximumTextCharacters)
        self.maximumImagePixelCount = max(1, maximumImagePixelCount)
        self.maximumVisionImageSide = max(64, maximumVisionImageSide)
        self.maximumStoredImageBytes = max(64 * 1_024, maximumStoredImageBytes)
    }

    func allowsImage(width: Int, height: Int) -> Bool {
        width > 0
            && height > 0
            && width <= maximumImagePixelCount / height
    }
}

/// Extracts text from user-selected local files. It does not upload files or make network requests.
nonisolated struct LocalDocumentExtractor: Sendable {
    let limits: LocalDocumentExtractionLimits

    init(limits: LocalDocumentExtractionLimits = .default) {
        self.limits = limits
    }

    func extract(
        from url: URL,
        preferVisionPixelsOnly: Bool = false,
        includeVisionImageData: Bool = true
    ) async throws -> DocumentAttachment {
        let limits = limits
        return try await Task.detached(priority: .userInitiated) {
            try Self.extractSynchronously(
                from: url,
                limits: limits,
                preferVisionPixelsOnly: preferVisionPixelsOnly,
                includeVisionImageData: includeVisionImageData
            )
        }.value
    }

    /// Parses text data separately so decoding and source references can be tested without UI or files.
    static func parseTextDocument(
        data: Data,
        fileName: String,
        format: DocumentAttachmentFormat,
        limits: LocalDocumentExtractionLimits = .default
    ) throws -> DocumentAttachment {
        guard format == .plainText || format == .markdown || format == .csv else {
            throw LocalDocumentExtractionError.unsupportedFileType(fileName)
        }
        guard data.count <= limits.maximumFileSizeBytes else {
            throw LocalDocumentExtractionError.fileTooLarge(fileName, limits.maximumFileSizeBytes)
        }

        let text = try decodeText(data, fileName: fileName)
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw LocalDocumentExtractionError.noTextFound(fileName)
        }

        let isTruncated = text.count > limits.maximumTextCharacters
        let boundedText = isTruncated ? String(text.prefix(limits.maximumTextCharacters)) : text
        let lineCount = countLines(in: boundedText)
        let segment = DocumentTextSegment(
            text: boundedText,
            source: DocumentSourceReference(
                fileName: fileName,
                pageNumber: nil,
                lineStart: 1,
                lineEnd: lineCount,
                imageRegion: nil
            )
        )
        return DocumentAttachment(
            id: UUID(),
            fileName: fileName,
            format: format,
            segments: [segment],
            isTruncated: isTruncated
        )
    }

    private static func extractSynchronously(
        from url: URL,
        limits: LocalDocumentExtractionLimits,
        preferVisionPixelsOnly: Bool = false,
        includeVisionImageData: Bool = true
    ) throws -> DocumentAttachment {
        guard url.isFileURL else {
            throw LocalDocumentExtractionError.notAFileURL
        }

        let fileName = url.lastPathComponent
        guard let format = format(for: url.pathExtension) else {
            throw LocalDocumentExtractionError.unsupportedFileType(fileName)
        }

        return try withSecurityScopedAccess(to: url) {
            let values: URLResourceValues
            do {
                values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
            } catch {
                throw LocalDocumentExtractionError.cannotReadFile(fileName)
            }
            guard values.isSymbolicLink != true, values.isRegularFile == true, let fileSize = values.fileSize else {
                throw LocalDocumentExtractionError.cannotReadFile(fileName)
            }
            guard fileSize <= limits.maximumFileSizeBytes else {
                throw LocalDocumentExtractionError.fileTooLarge(fileName, limits.maximumFileSizeBytes)
            }

            switch format {
            case .pdf:
                return try extractPDF(at: url, fileName: fileName, limits: limits)
            case .image:
                return try recognizeImage(
                    at: url,
                    fileName: fileName,
                    limits: limits,
                    preferVisionPixelsOnly: preferVisionPixelsOnly,
                    includeVisionImageData: includeVisionImageData
                )
            case .plainText, .markdown, .csv:
                let data: Data
                do {
                    data = try Data(contentsOf: url)
                } catch {
                    throw LocalDocumentExtractionError.cannotReadFile(fileName)
                }
                return try parseTextDocument(data: data, fileName: fileName, format: format, limits: limits)
            }
        }
    }

    private static func format(for fileExtension: String) -> DocumentAttachmentFormat? {
        switch fileExtension.lowercased() {
        case "pdf": .pdf
        case "jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "bmp", "gif": .image
        case "txt", "swift", "py", "ts", "tsx", "js", "jsx", "json", "rs", "go", "yaml", "yml", "toml", "sh": .plainText
        case "md", "markdown": .markdown
        case "csv": .csv
        default: nil
        }
    }

    private static func extractPDF(
        at url: URL,
        fileName: String,
        limits: LocalDocumentExtractionLimits
    ) throws -> DocumentAttachment {
        guard let document = PDFDocument(url: url) else {
            throw LocalDocumentExtractionError.cannotReadFile(fileName)
        }
        guard !document.isLocked else {
            throw LocalDocumentExtractionError.lockedPDF(fileName)
        }

        var segments = [DocumentTextSegment]()
        var totalCharacters = 0
        var isTruncated = document.pageCount > limits.maximumPDFPageCount
        let pageLimit = min(document.pageCount, limits.maximumPDFPageCount)
        for pageIndex in 0..<pageLimit {
            try Task.checkCancellation()
            let remainingCharacters = limits.maximumTextCharacters - totalCharacters
            guard remainingCharacters > 0 else {
                isTruncated = true
                break
            }

            let extractedPageText: String? = autoreleasepool {
                guard let page = document.page(at: pageIndex) else {
                    return nil
                }
                let directText = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return directText.isEmpty ? (ocrText(for: page) ?? "") : directText
            }
            guard let pageText = extractedPageText, !pageText.isEmpty else {
                continue
            }

            let pageWasTruncated = pageText.count > remainingCharacters
            let boundedPageText = pageWasTruncated
                ? String(pageText.prefix(remainingCharacters))
                : pageText
            segments.append(
                DocumentTextSegment(
                    text: boundedPageText,
                    source: DocumentSourceReference(
                        fileName: fileName,
                        pageNumber: pageIndex + 1,
                        lineStart: nil,
                        lineEnd: nil,
                        imageRegion: nil
                    )
                )
            )
            totalCharacters += boundedPageText.count
            if pageWasTruncated {
                isTruncated = true
                break
            }
            if totalCharacters == limits.maximumTextCharacters,
               (pageIndex + 1 < pageLimit || document.pageCount > pageLimit) {
                isTruncated = true
                break
            }
        }

        guard !segments.isEmpty else {
            throw LocalDocumentExtractionError.noTextFound(fileName)
        }
        return DocumentAttachment(
            id: UUID(),
            fileName: fileName,
            format: .pdf,
            segments: segments,
            isTruncated: isTruncated
        )
    }

    private static func ocrText(for page: PDFPage) -> String? {
        let bounds = page.bounds(for: .mediaBox)
        // A damaged page can report an endless size, which cannot become a number of pixels.
        guard bounds.width > 0, bounds.height > 0, bounds.width.isFinite, bounds.height.isFinite else { return nil }
        let maxSide: CGFloat = 1600
        let scale = min(maxSide / max(bounds.width, bounds.height), 2.0)
        let width = max(Int(bounds.width * scale), 1)
        let height = max(Int(bounds.height * scale), 1)

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }

        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -bounds.origin.x, y: -bounds.origin.y)
        page.draw(with: .mediaBox, to: context)

        guard let cgImage = context.makeImage() else { return nil }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([request])
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        let joined = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? nil : joined
    }

    private static func recognizeImage(
        at url: URL,
        fileName: String,
        limits: LocalDocumentExtractionLimits,
        preferVisionPixelsOnly: Bool = false,
        includeVisionImageData: Bool = true
    ) throws -> DocumentAttachment {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else {
            throw LocalDocumentExtractionError.cannotReadFile(fileName)
        }
        guard limits.allowsImage(width: width, height: height) else {
            throw LocalDocumentExtractionError.imageTooLarge(
                fileName,
                limits.maximumImagePixelCount
            )
        }
        let visionImageData = (includeVisionImageData || preferVisionPixelsOnly)
            ? try compactVisionImage(at: url, fileName: fileName, limits: limits)
            : nil
        if preferVisionPixelsOnly {
            return DocumentAttachment(
                id: UUID(),
                fileName: fileName,
                format: .image,
                segments: [],
                isTruncated: false,
                imageData: visionImageData
            )
        }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true

        do {
            let handler = VNImageRequestHandler(url: url, options: [:])
            try handler.perform([request])
        } catch {
            throw LocalDocumentExtractionError.cannotReadFile(fileName)
        }

        let observations = (request.results ?? []).compactMap { observation -> (String, CGRect)? in
            guard let recognizedText = observation.topCandidates(1).first?.string
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !recognizedText.isEmpty
            else {
                return nil
            }
            return (recognizedText, observation.boundingBox)
        }
        .sorted { lhs, rhs in
            if abs(lhs.1.midY - rhs.1.midY) > 0.015 {
                return lhs.1.midY > rhs.1.midY
            }
            return lhs.1.minX < rhs.1.minX
        }

        guard !observations.isEmpty else {
            return DocumentAttachment(
                id: UUID(),
                fileName: fileName,
                format: .image,
                segments: [],
                isTruncated: false,
                imageData: visionImageData
            )
        }

        var totalCharacters = 0
        var isTruncated = false
        var segments = [DocumentTextSegment]()
        for (index, observation) in observations.enumerated() {
            let remainingCharacters = limits.maximumTextCharacters - totalCharacters
            guard remainingCharacters > 0 else {
                isTruncated = true
                break
            }

            let textWasTruncated = observation.0.count > remainingCharacters
            let boundedText = textWasTruncated
                ? String(observation.0.prefix(remainingCharacters))
                : observation.0
            let box = observation.1
            let region = DocumentOCRRegion(
                index: index + 1,
                x: Double(box.minX),
                y: Double(box.minY),
                width: Double(box.width),
                height: Double(box.height)
            )
            segments.append(DocumentTextSegment(
                text: boundedText,
                source: DocumentSourceReference(
                    fileName: fileName,
                    pageNumber: nil,
                    lineStart: nil,
                    lineEnd: nil,
                    imageRegion: region
                )
            ))
            totalCharacters += boundedText.count
            if textWasTruncated {
                isTruncated = true
                break
            }
            if totalCharacters == limits.maximumTextCharacters, index + 1 < observations.count {
                isTruncated = true
                break
            }
        }
        return DocumentAttachment(
            id: UUID(),
            fileName: fileName,
            format: .image,
            segments: segments,
            isTruncated: isTruncated,
            imageData: visionImageData
        )
    }

    /// Persists an oriented, downscaled JPEG for later VLM use instead of embedding the original file.
    private static func compactVisionImage(
        at url: URL,
        fileName: String,
        limits: LocalDocumentExtractionLimits
    ) throws -> Data {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            throw LocalDocumentExtractionError.cannotReadFile(fileName)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: limits.maximumVisionImageSide
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw LocalDocumentExtractionError.cannotReadFile(fileName)
        }

        for quality: Double in [0.82, 0.68, 0.54, 0.40] {
            let output = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(
                output as CFMutableData,
                "public.jpeg" as CFString,
                1,
                nil
            ) else {
                throw LocalDocumentExtractionError.cannotReadFile(fileName)
            }
            CGImageDestinationAddImage(
                destination,
                thumbnail,
                [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
            )
            guard CGImageDestinationFinalize(destination) else {
                throw LocalDocumentExtractionError.cannotReadFile(fileName)
            }
            let data = output as Data
            if data.count <= limits.maximumStoredImageBytes {
                return data
            }
        }

        throw LocalDocumentExtractionError.visionImageTooLarge(
            fileName,
            limits.maximumStoredImageBytes
        )
    }

    private static func decodeText(_ data: Data, fileName: String) throws -> String {
        let bytes = [UInt8](data)
        let text: String?
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) {
            text = String(data: Data(bytes.dropFirst(3)), encoding: .utf8)
        } else if bytes.starts(with: [0xFF, 0xFE]) {
            text = String(data: Data(bytes.dropFirst(2)), encoding: .utf16LittleEndian)
        } else if bytes.starts(with: [0xFE, 0xFF]) {
            text = String(data: Data(bytes.dropFirst(2)), encoding: .utf16BigEndian)
        } else {
            text = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .windowsCP1252)
        }

        guard let text, !text.unicodeScalars.contains(where: { $0.value == 0 }) else {
            throw LocalDocumentExtractionError.unsupportedTextEncoding(fileName)
        }
        return text
    }

    private static func countLines(in text: String) -> Int {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let components = normalized.components(separatedBy: "\n")
        let count = components.last == "" ? components.count - 1 : components.count
        return max(1, count)
    }

    private static func withSecurityScopedAccess<T>(to url: URL, perform operation: () throws -> T) rethrows -> T {
        let didStartAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                url.stopAccessingSecurityScopedResource()
            }
        }
        return try operation()
    }
}

nonisolated enum LocalDocumentExtractionError: Error, LocalizedError, Equatable, Sendable {
    case notAFileURL
    case unsupportedFileType(String)
    case cannotReadFile(String)
    case fileTooLarge(String, Int)
    case imageTooLarge(String, Int)
    case visionImageTooLarge(String, Int)
    case lockedPDF(String)
    case noTextFound(String)
    case unsupportedTextEncoding(String)

    var errorDescription: String? {
        switch self {
        case .notAFileURL:
            return localizedString("Choose a local file to attach.")
        case .unsupportedFileType(let fileName):
            return localizedString("\(fileName) is not a supported document or image type.")
        case .cannotReadFile(let fileName):
            return localizedString("\(fileName) could not be read.")
        case .fileTooLarge(let fileName, let limitBytes):
            let limitDescription = limitBytes >= 1_024 * 1_024
                ? localizedString("\(limitBytes / 1_024 / 1_024) MB")
                : localizedString("\(limitBytes) bytes")
            return localizedString("\(fileName) is larger than the \(limitDescription) attachment limit.")
        case .imageTooLarge(let fileName, let maximumPixels):
            return String(
                localized: "\(fileName) exceeds the \(maximumPixels / 1_000_000) MP pixel limit for local OCR."
            )
        case .visionImageTooLarge(let fileName, let maximumBytes):
            return String(
                localized: "\(fileName) could not be reduced below the \(maximumBytes / 1_024) KB local image limit."
            )
        case .lockedPDF(let fileName):
            return localizedString("\(fileName) is password-protected and cannot be read.")
        case .noTextFound(let fileName):
            return localizedString("No readable text was found in \(fileName).")
        case .unsupportedTextEncoding(let fileName):
            return localizedString("\(fileName) does not use a supported text encoding.")
        }
    }
}
