import Foundation
import Testing
@testable import Local_MLX

@Suite("Local document extraction")
struct LocalDocumentExtractorTests {
    @Test("keeps CSV quoting and records source lines")
    func parsesCSVWithSourceLineRange() throws {
        let csv = "name,notes\nAda,\"local, private\"\nLin,\"said \"\"hello\"\"\""
        let attachment = try LocalDocumentExtractor.parseTextDocument(
            data: Data(csv.utf8),
            fileName: "people.csv",
            format: .csv
        )

        #expect(attachment.format == .csv)
        #expect(attachment.extractedText == csv)
        #expect(attachment.segments.count == 1)
        #expect(attachment.segments[0].source.label == "people.csv, lines 1–3")
        #expect(attachment.promptContext.contains("[Source: people.csv, lines 1–3]"))
        #expect(!attachment.isTruncated)
    }

    @Test("removes a UTF-8 byte order mark from Markdown")
    func parsesUTF8BOMMarkdown() throws {
        let bytes = Data([0xEF, 0xBB, 0xBF]) + Data("# Notes\nOffline".utf8)
        let attachment = try LocalDocumentExtractor.parseTextDocument(
            data: bytes,
            fileName: "notes.md",
            format: .markdown
        )

        #expect(attachment.extractedText == "# Notes\nOffline")
        #expect(attachment.segments[0].source.lineStart == 1)
        #expect(attachment.segments[0].source.lineEnd == 2)
    }

    @Test("caps extracted text and marks the prompt context as incomplete")
    func capsTextAndMarksTruncation() throws {
        let limits = LocalDocumentExtractionLimits(
            maximumFileSizeBytes: 1_024,
            maximumPDFPageCount: 2,
            maximumTextCharacters: 5
        )
        let attachment = try LocalDocumentExtractor.parseTextDocument(
            data: Data("123456789".utf8),
            fileName: "long.txt",
            format: .plainText,
            limits: limits
        )

        #expect(attachment.extractedText == "12345")
        #expect(attachment.isTruncated)
        #expect(attachment.promptContext.contains("excerpt truncated"))
        #expect(attachment.segments[0].source.lineEnd == 1)
    }

    @Test("rejects files that exceed the configured size cap")
    func rejectsOversizeText() throws {
        let limits = LocalDocumentExtractionLimits(
            maximumFileSizeBytes: 4,
            maximumPDFPageCount: 2,
            maximumTextCharacters: 5
        )

        do {
            _ = try LocalDocumentExtractor.parseTextDocument(
                data: Data("12345".utf8),
                fileName: "large.txt",
                format: .plainText,
                limits: limits
            )
            Issue.record("An oversize document was accepted.")
        } catch let error as LocalDocumentExtractionError {
            #expect(error == .fileTooLarge("large.txt", 4))
        }
    }

    @Test("rejects empty documents and non-text parser formats")
    func rejectsEmptyAndWrongFormats() throws {
        do {
            _ = try LocalDocumentExtractor.parseTextDocument(
                data: Data(" \n\t".utf8),
                fileName: "empty.txt",
                format: .plainText
            )
            Issue.record("An empty text document was accepted.")
        } catch let error as LocalDocumentExtractionError {
            #expect(error == .noTextFound("empty.txt"))
        }

        do {
            _ = try LocalDocumentExtractor.parseTextDocument(
                data: Data("text".utf8),
                fileName: "image.png",
                format: .image
            )
            Issue.record("The text parser accepted an image format.")
        } catch let error as LocalDocumentExtractionError {
            #expect(error == .unsupportedFileType("image.png"))
        }
    }

    @Test("rejects image dimensions above the local OCR pixel limit without overflow")
    func enforcesImagePixelLimit() {
        let limits = LocalDocumentExtractionLimits(
            maximumFileSizeBytes: 1_024,
            maximumPDFPageCount: 2,
            maximumTextCharacters: 100,
            maximumImagePixelCount: 1_000_000
        )

        #expect(limits.allowsImage(width: 1_000, height: 1_000))
        #expect(!limits.allowsImage(width: 2_000, height: 1_000))
        #expect(!limits.allowsImage(width: Int.max, height: 2))
        #expect(!limits.allowsImage(width: 100, height: 0))
    }

    @Test("extracts a local TXT file with filename provenance")
    func extractsLocalTextFile() async throws {
        let temporaryDirectory = try DocumentTemporaryDirectory()
        let fileURL = temporaryDirectory.url.appendingPathComponent("brief.txt")
        try Data("First line\nSecond line".utf8).write(to: fileURL)

        let attachment = try await LocalDocumentExtractor().extract(from: fileURL)

        #expect(attachment.fileName == "brief.txt")
        #expect(attachment.extractedText == "First line\nSecond line")
        #expect(attachment.segments[0].source.label == "brief.txt, lines 1–2")
    }
}

private final class DocumentTemporaryDirectory {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Local-MLX-Documents-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}
