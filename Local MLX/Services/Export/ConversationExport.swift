import Foundation
import UniformTypeIdentifiers

nonisolated enum ExportFormat: String, CaseIterable, Sendable {
    case markdown
    case pdf
    case word

    var fileExtension: String {
        switch self {
        case .markdown: "md"
        case .pdf: "pdf"
        case .word: "docx"
        }
    }

    var contentType: UTType {
        switch self {
        case .markdown: .markdown
        case .pdf: .pdf
        case .word: .wordDocument
        }
    }
}

extension UTType {
    nonisolated static let wordDocument = UTType(filenameExtension: "docx") ?? .data
}

nonisolated struct ExportRun: Equatable, Sendable {
    var text: String
    var isBold = false
    var isItalic = false
    var isCode = false
}

nonisolated enum ExportStyle: Equatable, Sendable {
    case title
    case heading(Int)
    case body
    case listItem
    case quote
    case code
    case detail
}

/// What a PDF or a Word file is made of, read from the Markdown of a chat.
nonisolated enum ExportElement: Equatable, Sendable {
    case paragraph(ExportStyle, [ExportRun])
    case table([[String]])
    case divider
}

nonisolated enum ConversationExport {
    static func elements(for conversation: LocalConversation) -> [ExportElement] {
        var elements: [ExportElement] = [
            .paragraph(.title, [ExportRun(text: conversation.title)]),
            .paragraph(.detail, [ExportRun(text: localizedString(
                "Created: \(conversation.createdAt.formatted(date: .long, time: .shortened))"
            ))]),
        ]
        for message in conversation.messages {
            let speaker = message.role == .user
                ? localizedString("You")
                : (message.modelName ?? conversation.modelName ?? "Local MLX")
            elements.append(.paragraph(.heading(2), [ExportRun(text: speaker)]))
            elements += self.elements(markdown: message.content)
            for attachment in message.attachments ?? [] {
                elements.append(.paragraph(.detail, [ExportRun(text: attachment.fileName)]))
            }
            elements += sources(of: message)
        }
        return elements
    }

    static func elements(forReply message: ChatMessage) -> [ExportElement] {
        elements(markdown: message.content)
    }

    private static func sources(of message: ChatMessage) -> [ExportElement] {
        (message.webSources ?? []).enumerated().map { index, source in
            .paragraph(.detail, [ExportRun(text: "[\(index + 1)] \(source.title) – \(source.url.absoluteString)")])
        }
    }

    static func elements(markdown: String) -> [ExportElement] {
        MarkdownBlockParser.parse(markdown).flatMap { block -> [ExportElement] in
            switch block {
            case .text(_, let content):
                content.components(separatedBy: "\n\n")
                    .filter { !$0.isEmpty }
                    .map { .paragraph(.body, runs($0)) }
            case .heading(_, let level, let content):
                [.paragraph(.heading(level), runs(content))]
            case .blockquote(_, let content):
                [.paragraph(.quote, runs(content))]
            case .bulletList(_, let ordered, let items):
                items.enumerated().map { index, item in
                    .paragraph(.listItem, [ExportRun(text: ordered ? "\(index + 1). " : "• ")] + runs(item))
                }
            case .divider:
                [.divider]
            case .mathBlock(_, let latex):
                [.paragraph(.code, [ExportRun(text: latex, isCode: true)])]
            case .code(_, _, let code, _):
                [.paragraph(.code, [ExportRun(text: code, isCode: true)])]
            case .table(_, let headers, _, let rows):
                [.table(([headers] + rows).map { $0.map { runs($0).map(\.text).joined() } })]
            }
        }
    }

    /// Bold, italic, code and link targets inside one paragraph.
    static func runs(_ markdown: String) -> [ExportRun] {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        guard let attributed = try? AttributedString(markdown: markdown, options: options) else {
            return [ExportRun(text: markdown)]
        }
        return attributed.runs.map { run in
            var text = String(attributed[run.range].characters)
            let intent = run.inlinePresentationIntent ?? []
            if let link = run.link, link.absoluteString != text {
                text += " (\(link.absoluteString))"
            }
            return ExportRun(
                text: text,
                isBold: intent.contains(.stronglyEmphasized),
                isItalic: intent.contains(.emphasized),
                isCode: intent.contains(.code)
            )
        }
    }

    static func data(for elements: [ExportElement], as format: ExportFormat) -> Data {
        switch format {
        case .pdf: PDFExporter.data(for: elements)
        case .word: DocxExporter.data(for: elements)
        case .markdown: Data(plainText(elements).utf8)
        }
    }

    static func plainText(_ elements: [ExportElement]) -> String {
        elements.map { element in
            switch element {
            case .paragraph(_, let runs): runs.map(\.text).joined()
            case .table(let rows): rows.map { $0.joined(separator: " | ") }.joined(separator: "\n")
            case .divider: "---"
            }
        }.joined(separator: "\n\n")
    }

    /// A file name taken from a chat title, without the characters a path cannot hold.
    static func filename(_ title: String, format: ExportFormat) -> String {
        let cleaned = title
            .components(separatedBy: CharacterSet(charactersIn: "/\\:").union(.newlines).union(.controlCharacters))
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespaces)
        let name = cleaned.isEmpty ? "Conversation" : String(cleaned.prefix(80))
        return "\(name).\(format.fileExtension)"
    }
}
