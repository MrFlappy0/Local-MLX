import CoreGraphics
import Foundation
import Testing
#if os(macOS)
import AppKit
#endif
@testable import Local_MLX

@Suite("Saved prompt placeholders")
struct PromptVariableTests {
    private let now = Date(timeIntervalSince1970: 0)
    private let english = Locale(identifier: "en_US")

    @Test("placeholders are filled once, and pasted text is left alone")
    func expands() {
        let result = PromptVariables.expand(
            "{selection} / {clipboard} / {other} {",
            selection: "typed",
            clipboard: { "{date}" },
            now: now,
            locale: english
        )

        #expect(result == "typed / {date} / {other} {")
    }

    @Test("the clipboard is only read when a prompt asks for it")
    func readsClipboardOnDemand() {
        var reads = 0
        _ = PromptVariables.expand("Plain", selection: "", clipboard: { reads += 1; return "" })

        #expect(reads == 0)
    }

    @Test("typed text stays when the prompt has no place for it")
    func keepsDraft() {
        #expect(PromptVariables.draft(applying: "Translate:", to: "hello", clipboard: { nil }) == "Translate:\n\nhello")
        #expect(PromptVariables.draft(applying: "Say {selection}!", to: "hello", clipboard: { nil }) == "Say hello!")
    }
}

@Suite("Actions on text from other apps")
struct QuickTextActionTests {
    @Test("the text follows the instruction", arguments: QuickTextAction.allCases)
    func buildsPrompts(action: QuickTextAction) {
        #expect(action.prompt(for: "Bonjour").hasSuffix("\n\nBonjour"))
    }

    @Test("translation has a second language for text already in the first")
    func choosesLanguages() {
        let languages = QuickTextAction.languages(["fr-FR", "fr-CA"])

        #expect(languages.target != languages.fallback)
    }
}

@Suite("PDF and Word export")
struct ExportTests {
    private let markdown = "# Report\n\nSome **bold** and `code` text.\n\n- one\n- two\n\n| A | B |\n|---|---|\n| 1 | <2> |"

    @Test("Markdown becomes styled paragraphs and tables")
    func readsMarkdown() {
        let elements = ConversationExport.elements(markdown: markdown)

        #expect(elements.first == .paragraph(.heading(1), [ExportRun(text: "Report")]))
        #expect(elements.contains(.table([["A", "B"], ["1", "<2>"]])))
        #expect(ConversationExport.runs("a **b**").contains(ExportRun(text: "b", isBold: true)))
    }

    #if os(macOS)
    @Test("a Word file opens with the system's reader")
    func writesWord() throws {
        let data = ConversationExport.data(for: ConversationExport.elements(markdown: markdown), as: .word)

        let document = try NSAttributedString(
            data: data,
            options: [.documentType: NSAttributedString.DocumentType.officeOpenXML],
            documentAttributes: nil
        )

        #expect(document.string.contains("Some bold and code text."))
        #expect(document.string.contains("<2>"))
    }
    #endif

    @Test("a long chat makes a PDF of several pages")
    func writesPDF() throws {
        let long = Array(repeating: "A paragraph that takes some room on the page.", count: 200)
            .joined(separator: "\n\n")
        let data = ConversationExport.data(for: ConversationExport.elements(markdown: long), as: .pdf)
        let provider = try #require(CGDataProvider(data: data as CFData))
        let document = try #require(CGPDFDocument(provider))

        #expect(document.numberOfPages > 1)
    }

    @Test("file names cannot leave their folder")
    func cleansNames() {
        #expect(ConversationExport.filename("a/b:c\nd", format: .pdf) == "a-b-c-d.pdf")
        #expect(ConversationExport.filename("  ", format: .word) == "Conversation.docx")
    }

    @Test("the zip checksum matches the reference value")
    func checksums() {
        #expect(StoredZip.crc32(Data("123456789".utf8)) == 0xCBF4_3926)
    }
}
