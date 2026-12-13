import Foundation
import Testing
@testable import Local_MLX

@Suite("Markdown message parser")
struct MarkdownMessageParserTests {
    @Test("splits prose and fenced code blocks with language tags")
    func splitsProseAndCodeBlocks() {
        let input = """
        Voici un exemple Swift :

        ```swift
        let answer = 42
        print(answer)
        ```

        Et une conclusion concise.
        """

        let blocks = MarkdownBlockParser.parse(input)
        #expect(blocks.count == 3)
        #expect(blocks[0] == .text(id: 0, content: "Voici un exemple Swift :"))
        #expect(blocks[1] == .code(id: 1, language: "swift", code: "let answer = 42\nprint(answer)", isClosed: true))
        #expect(blocks[2] == .text(id: 2, content: "Et une conclusion concise."))
    }

    @Test("keeps unclosed streaming code fences intact")
    func handlesStreamingUnclosedFence() {
        let input = """
        Début :
        ```python
        x = 1
        """

        let blocks = MarkdownBlockParser.parse(input)
        #expect(blocks.count == 2)
        #expect(blocks[0] == .text(id: 0, content: "Début :"))
        #expect(blocks[1] == .code(id: 1, language: "python", code: "x = 1", isClosed: false))
    }

    @Test("parses GFM pipe tables with column alignments")
    func parsesPipeTables() {
        let input = """
        Comparatif :

        | Modèle | Vitesse | Mémoire |
        | :--- | :---: | ---: |
        | Qwen 7B | 58 tok/s | 4.3 Go |
        | Llama 3B | 92 tok/s | 2.1 Go |
        """

        let blocks = MarkdownBlockParser.parse(input)
        #expect(blocks.count == 2)
        #expect(blocks[0] == .text(id: 0, content: "Comparatif :"))
        #expect(blocks[1] == .table(
            id: 1,
            headers: ["Modèle", "Vitesse", "Mémoire"],
            alignments: [.leading, .center, .trailing],
            rows: [
                ["Qwen 7B", "58 tok/s", "4.3 Go"],
                ["Llama 3B", "92 tok/s", "2.1 Go"],
            ]
        ))
    }

    @Test("highlights supported languages without dropping characters")
    func highlightsSupportedLanguages() {
        let swiftSample = "let value = 42 // comment\nprint(\"hello\")"
        let highlighted = MarkdownSyntaxHighlighter.highlight(swiftSample, language: "swift")
        #expect(String(highlighted.characters) == swiftSample)

        let jsonSample = #"{"ok": true, "count": 3}"#
        let highlightedJSON = MarkdownSyntaxHighlighter.highlight(jsonSample, language: "json")
        #expect(String(highlightedJSON.characters) == jsonSample)
    }
}
