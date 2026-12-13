import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

nonisolated enum MarkdownTableAlignment: Equatable, Sendable {
    case leading
    case center
    case trailing
}

nonisolated enum MarkdownBlock: Equatable, Sendable, Identifiable {
    case text(id: Int, content: String)
    case heading(id: Int, level: Int, content: String)
    case blockquote(id: Int, content: String)
    case bulletList(id: Int, ordered: Bool, items: [String])
    case divider(id: Int)
    case mathBlock(id: Int, latex: String)
    case code(id: Int, language: String?, code: String, isClosed: Bool)
    case table(id: Int, headers: [String], alignments: [MarkdownTableAlignment], rows: [[String]])

    var id: Int {
        switch self {
        case .text(let id, _),
             .heading(let id, _, _),
             .blockquote(let id, _),
             .bulletList(let id, _, _),
             .divider(let id),
             .mathBlock(let id, _),
             .code(let id, _, _, _),
             .table(let id, _, _, _):
            id
        }
    }
}

nonisolated enum MarkdownBlockParser {
    static func parse(_ source: String) -> [MarkdownBlock] {
        guard !source.isEmpty else { return [] }

        var blocks: [MarkdownBlock] = []
        var currentTextLines: [String] = []
        var currentCodeLines: [String] = []
        var activeFenceLanguage: String?
        var inCodeBlock = false
        var blockIndex = 0

        let lines = source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)

        func flushText() {
            let joined = currentTextLines.joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty {
                blocks.append(.text(id: blockIndex, content: joined))
                blockIndex += 1
            }
            currentTextLines.removeAll(keepingCapacity: true)
        }

        func flushCode(isClosed: Bool) {
            let joined = currentCodeLines.joined(separator: "\n")
            blocks.append(.code(id: blockIndex, language: activeFenceLanguage, code: joined, isClosed: isClosed))
            blockIndex += 1
            currentCodeLines.removeAll(keepingCapacity: true)
            activeFenceLanguage = nil
        }

        var lineIndex = 0
        while lineIndex < lines.count {
            let line = lines[lineIndex]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                if inCodeBlock {
                    flushCode(isClosed: true)
                    inCodeBlock = false
                } else {
                    flushText()
                    let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                    activeFenceLanguage = lang.isEmpty ? nil : lang
                    inCodeBlock = true
                }
                lineIndex += 1
                continue
            }

            if inCodeBlock {
                currentCodeLines.append(line)
                lineIndex += 1
                continue
            }

            // Block math: $$ ... $$ or \[ ... \]
            if trimmed == "$$" || trimmed == "\\[" || (trimmed.hasPrefix("$$") && trimmed.hasSuffix("$$") && trimmed.count > 4) || (trimmed.hasPrefix("\\[") && trimmed.hasSuffix("\\]") && trimmed.count > 4) {
                flushText()
                if trimmed.hasPrefix("$$") && trimmed.hasSuffix("$$") && trimmed.count > 4 {
                    let inner = String(trimmed.dropFirst(2).dropLast(2)).trimmingCharacters(in: .whitespaces)
                    blocks.append(.mathBlock(id: blockIndex, latex: inner))
                    blockIndex += 1
                    lineIndex += 1
                    continue
                }
                if trimmed.hasPrefix("\\[") && trimmed.hasSuffix("\\]") && trimmed.count > 4 {
                    let inner = String(trimmed.dropFirst(2).dropLast(2)).trimmingCharacters(in: .whitespaces)
                    blocks.append(.mathBlock(id: blockIndex, latex: inner))
                    blockIndex += 1
                    lineIndex += 1
                    continue
                }
                let closingToken = trimmed == "$$" ? "$$" : "\\]"
                var mathLines: [String] = []
                lineIndex += 1
                while lineIndex < lines.count {
                    let candidate = lines[lineIndex]
                    if candidate.trimmingCharacters(in: .whitespaces) == closingToken {
                        lineIndex += 1
                        break
                    }
                    mathLines.append(candidate)
                    lineIndex += 1
                }
                let latex = mathLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                if !latex.isEmpty {
                    blocks.append(.mathBlock(id: blockIndex, latex: latex))
                    blockIndex += 1
                }
                continue
            }

            // Horizontal rule (--- or *** or ___)
            if isHorizontalRule(trimmed) {
                flushText()
                blocks.append(.divider(id: blockIndex))
                blockIndex += 1
                lineIndex += 1
                continue
            }

            // Headings (# through ####)
            if let heading = parseHeading(trimmed) {
                flushText()
                blocks.append(.heading(id: blockIndex, level: heading.level, content: heading.content))
                blockIndex += 1
                lineIndex += 1
                continue
            }

            // Blockquote (> ...)
            if trimmed.hasPrefix(">") {
                flushText()
                var quoteLines: [String] = []
                while lineIndex < lines.count {
                    let candidate = lines[lineIndex].trimmingCharacters(in: .whitespaces)
                    guard candidate.hasPrefix(">") else { break }
                    var stripped = String(candidate.dropFirst())
                    if stripped.hasPrefix(" ") { stripped.removeFirst() }
                    quoteLines.append(stripped)
                    lineIndex += 1
                }
                let quoteText = quoteLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                if !quoteText.isEmpty {
                    blocks.append(.blockquote(id: blockIndex, content: quoteText))
                    blockIndex += 1
                }
                continue
            }

            // Detect GFM pipe table: header with `|` followed by alignment separator line.
            if lineIndex + 1 < lines.count,
               line.contains("|"),
               let alignments = parseTableSeparator(lines[lineIndex + 1]) {
                let rawHeaders = splitTableRow(line)
                if !rawHeaders.isEmpty {
                    flushText()
                    let columnCount = max(rawHeaders.count, alignments.count)
                    let headers = padRow(rawHeaders, to: columnCount)
                    let normalizedAlignments = alignments + Array(
                        repeating: MarkdownTableAlignment.leading,
                        count: max(0, columnCount - alignments.count)
                    )
                    var rows: [[String]] = []
                    lineIndex += 2
                    while lineIndex < lines.count {
                        let candidate = lines[lineIndex]
                        let candidateTrimmed = candidate.trimmingCharacters(in: .whitespaces)
                        if candidateTrimmed.isEmpty || candidateTrimmed.hasPrefix("```") || !candidate.contains("|") {
                            break
                        }
                        rows.append(padRow(splitTableRow(candidate), to: columnCount))
                        lineIndex += 1
                    }
                    blocks.append(.table(
                        id: blockIndex,
                        headers: headers,
                        alignments: normalizedAlignments,
                        rows: rows
                    ))
                    blockIndex += 1
                    continue
                }
            }

            // Bullet or numbered lists
            if let listStart = parseListItem(trimmed) {
                flushText()
                let isOrdered = listStart.ordered
                var items: [String] = [listStart.content]
                lineIndex += 1
                while lineIndex < lines.count {
                    let candidate = lines[lineIndex].trimmingCharacters(in: .whitespaces)
                    if candidate.isEmpty { break }
                    if let nextItem = parseListItem(candidate), nextItem.ordered == isOrdered {
                        items.append(nextItem.content)
                        lineIndex += 1
                    } else if lines[lineIndex].hasPrefix("  ") || lines[lineIndex].hasPrefix("\t"), !items.isEmpty {
                        items[items.count - 1].append("\n" + candidate)
                        lineIndex += 1
                    } else {
                        break
                    }
                }
                blocks.append(.bulletList(id: blockIndex, ordered: isOrdered, items: items))
                blockIndex += 1
                continue
            }

            currentTextLines.append(line)
            lineIndex += 1
        }

        if inCodeBlock {
            flushCode(isClosed: false)
        } else {
            flushText()
        }

        return blocks
    }

    private static func isHorizontalRule(_ trimmed: String) -> Bool {
        guard trimmed.count >= 3 else { return false }
        let condensed = trimmed.filter { !$0.isWhitespace }
        guard condensed.count >= 3, let first = condensed.first,
              first == "-" || first == "*" || first == "_"
        else { return false }
        return condensed.allSatisfy { $0 == first }
    }

    private static func parseHeading(_ trimmed: String) -> (level: Int, content: String)? {
        var level = 0
        for char in trimmed {
            if char == "#" {
                level += 1
            } else {
                break
            }
        }
        guard (1...4).contains(level) else { return nil }
        let remainder = trimmed.dropFirst(level)
        guard remainder.first == " " else { return nil }
        let content = String(remainder).trimmingCharacters(in: .whitespaces)
        guard !content.isEmpty else { return nil }
        return (level, content)
    }

    private static func parseListItem(_ trimmed: String) -> (ordered: Bool, content: String)? {
        if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("• ") {
            let content = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            return content.isEmpty ? nil : (false, content)
        }
        var digitsCount = 0
        for char in trimmed {
            if char.isNumber {
                digitsCount += 1
            } else {
                break
            }
        }
        if digitsCount > 0 && digitsCount <= 4 {
            let afterDigits = trimmed.dropFirst(digitsCount)
            if afterDigits.hasPrefix(". ") || afterDigits.hasPrefix(") ") {
                let content = String(afterDigits.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                return content.isEmpty ? nil : (true, content)
            }
        }
        return nil
    }

    private static func splitTableRow(_ line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") {
            trimmed.removeFirst()
        }
        if trimmed.hasSuffix("|") && !trimmed.hasSuffix("\\|") {
            trimmed.removeLast()
        }

        var cells: [String] = []
        var current = ""
        var escaped = false
        for character in trimmed {
            if escaped {
                current.append(character)
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else if character == "|" {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current.removeAll(keepingCapacity: true)
            } else {
                current.append(character)
            }
        }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }

    private static func parseTableSeparator(_ line: String) -> [MarkdownTableAlignment]? {
        guard line.contains("-") && line.contains("|") else { return nil }
        let cells = splitTableRow(line)
        guard !cells.isEmpty else { return nil }

        var alignments: [MarkdownTableAlignment] = []
        for cell in cells {
            guard !cell.isEmpty else { return nil }
            let startsColon = cell.hasPrefix(":")
            let endsColon = cell.hasSuffix(":")
            var core = cell[...]
            if startsColon { core = core.dropFirst() }
            if endsColon && !core.isEmpty { core = core.dropLast() }
            guard core.count >= 3, core.allSatisfy({ $0 == "-" }) else { return nil }

            if startsColon && endsColon {
                alignments.append(.center)
            } else if endsColon {
                alignments.append(.trailing)
            } else {
                alignments.append(.leading)
            }
        }
        return alignments
    }

    private static func padRow(_ row: [String], to count: Int) -> [String] {
        if row.count == count { return row }
        if row.count > count { return Array(row.prefix(count)) }
        return row + Array(repeating: "", count: count - row.count)
    }
}

nonisolated enum MarkdownSyntaxLanguage: String, Equatable, Sendable {
    case swift
    case python
    case javascript
    case rust
    case go
    case cLike
    case sql
    case json
    case shell
    case html
    case css
    case yaml

    init?(fenceTag: String?) {
        guard let raw = fenceTag?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !raw.isEmpty
        else { return nil }

        switch raw {
        case "swift":
            self = .swift
        case "python", "py":
            self = .python
        case "javascript", "js", "typescript", "ts", "jsx", "tsx":
            self = .javascript
        case "rust", "rs":
            self = .rust
        case "go", "golang":
            self = .go
        case "c", "cpp", "c++", "h", "hpp", "metal", "objc", "objective-c", "java", "kotlin", "kt", "csharp", "cs":
            self = .cLike
        case "sql", "postgres", "sqlite", "mysql":
            self = .sql
        case "json", "jsonc", "jsonl":
            self = .json
        case "bash", "sh", "shell", "zsh":
            self = .shell
        case "html", "xml", "svg":
            self = .html
        case "css", "scss":
            self = .css
        case "yaml", "yml", "toml":
            self = .yaml
        default:
            return nil
        }
    }

    var usesSlashComments: Bool {
        switch self {
        case .swift, .javascript, .rust, .go, .cLike, .css:
            true
        case .python, .sql, .json, .shell, .html, .yaml:
            false
        }
    }

    var usesHashComments: Bool {
        switch self {
        case .python, .shell, .yaml:
            true
        case .swift, .javascript, .rust, .go, .cLike, .sql, .json, .html, .css:
            false
        }
    }
}

private final class HighlightCacheEntry: NSObject {
    let source: String
    let attributed: AttributedString

    nonisolated init(source: String, attributed: AttributedString) {
        self.source = source
        self.attributed = attributed
    }
}

nonisolated enum MarkdownSyntaxHighlighter {
    private nonisolated(unsafe) static let cache: NSCache<NSString, HighlightCacheEntry> = {
        let store = NSCache<NSString, HighlightCacheEntry>()
        store.countLimit = 256
        return store
    }()

    /// Linear O(L) syntax highlighter using incremental `String.Index` traversal and bounded caching.
    static func highlight(_ code: String, language: String?) -> AttributedString {
        guard !code.isEmpty else { return AttributedString() }
        guard let lang = MarkdownSyntaxLanguage(fenceTag: language) else {
            return AttributedString(code)
        }

        let cacheKey = "\(lang.rawValue)|\(code.hashValue)|\(code.utf8.count)" as NSString
        if let cached = cache.object(forKey: cacheKey), cached.source == code {
            return cached.attributed
        }

        var attributed = AttributedString(code)
        let end = code.endIndex
        var index = code.startIndex

        @inline(__always)
        func colorRange(_ lower: String.Index, _ upper: String.Index, color: Color) {
            guard upper > lower,
                  let attrLower = AttributedString.Index(lower, within: attributed),
                  let attrUpper = AttributedString.Index(upper, within: attributed)
            else { return }
            attributed[attrLower..<attrUpper].foregroundColor = color
        }

        @inline(__always)
        func nextChar(after idx: String.Index) -> Character? {
            let next = code.index(after: idx)
            return next < end ? code[next] : nil
        }

        let keywords = Self.keywords(for: lang)

        while index < end {
            let c = code[index]

            // 1. Line comments
            if lang.usesSlashComments, c == "/", nextChar(after: index) == "/" {
                let start = index
                while index < end && code[index] != "\n" {
                    code.formIndex(after: &index)
                }
                colorRange(start, index, color: .secondary)
                continue
            }
            if lang.usesHashComments, c == "#" {
                let start = index
                while index < end && code[index] != "\n" {
                    code.formIndex(after: &index)
                }
                colorRange(start, index, color: .secondary)
                continue
            }
            if lang == .sql, c == "-", nextChar(after: index) == "-" {
                let start = index
                while index < end && code[index] != "\n" {
                    code.formIndex(after: &index)
                }
                colorRange(start, index, color: .secondary)
                continue
            }

            // 2. Block comments (C-style & HTML comments)
            if lang.usesSlashComments, c == "/", nextChar(after: index) == "*" {
                let start = index
                code.formIndex(after: &index)
                if index < end { code.formIndex(after: &index) }
                while index < end {
                    if code[index] == "*", nextChar(after: index) == "/" {
                        code.formIndex(after: &index)
                        if index < end { code.formIndex(after: &index) }
                        break
                    }
                    code.formIndex(after: &index)
                }
                colorRange(start, index, color: .secondary)
                continue
            }

            // 3. HTML / XML tags
            if lang == .html, c == "<" {
                let start = index
                code.formIndex(after: &index)
                while index < end && code[index] != ">" && code[index] != "\n" {
                    code.formIndex(after: &index)
                }
                if index < end && code[index] == ">" {
                    code.formIndex(after: &index)
                }
                colorRange(start, index, color: .teal)
                continue
            }

            // 4. Strings (double, single, JS/CSS/SQL literals)
            if c == "\"" || (c == "'" && lang != .json) || (c == "`" && lang == .javascript) {
                let quote = c
                let start = index
                code.formIndex(after: &index)
                while index < end {
                    let current = code[index]
                    if current == "\\" {
                        code.formIndex(after: &index)
                        if index < end { code.formIndex(after: &index) }
                    } else if current == quote {
                        code.formIndex(after: &index)
                        break
                    } else if current == "\n" && quote != "`" {
                        break
                    } else {
                        code.formIndex(after: &index)
                    }
                }
                if lang == .json {
                    var lookahead = index
                    while lookahead < end && (code[lookahead] == " " || code[lookahead] == "\t") {
                        code.formIndex(after: &lookahead)
                    }
                    let isKey = lookahead < end && code[lookahead] == ":"
                    colorRange(start, index, color: isKey ? .cyan : .orange)
                } else {
                    colorRange(start, index, color: .orange)
                }
                continue
            }

            // 5. Attributes / decorators / shell variables
            if (lang == .swift || lang == .python || lang == .css) && c == "@" {
                let start = index
                code.formIndex(after: &index)
                while index < end && (code[index].isLetter || code[index].isNumber || code[index] == "_" || code[index] == "-") {
                    code.formIndex(after: &index)
                }
                colorRange(start, index, color: .teal)
                continue
            }
            if lang == .shell && c == "$" {
                let start = index
                code.formIndex(after: &index)
                if index < end && code[index] == "{" {
                    while index < end && code[index] != "}" {
                        code.formIndex(after: &index)
                    }
                    if index < end { code.formIndex(after: &index) }
                } else {
                    while index < end && (code[index].isLetter || code[index].isNumber || code[index] == "_") {
                        code.formIndex(after: &index)
                    }
                }
                colorRange(start, index, color: .teal)
                continue
            }

            // 6. Numbers
            if c.isNumber {
                let start = index
                while index < end {
                    let ch = code[index]
                    if ch.isNumber || ch == "." || ch == "_" || ch == "x"
                        || (ch >= "a" && ch <= "f") || (ch >= "A" && ch <= "F") {
                        code.formIndex(after: &index)
                    } else {
                        break
                    }
                }
                colorRange(start, index, color: .blue)
                continue
            }

            // 7. Identifiers / Keywords / Types
            if c.isLetter || c == "_" {
                let start = index
                while index < end && (code[index].isLetter || code[index].isNumber || code[index] == "_") {
                    code.formIndex(after: &index)
                }
                let slice = code[start..<index]
                let lookupKey = lang == .sql ? slice.uppercased() : String(slice)
                if keywords.contains(lookupKey) {
                    colorRange(start, index, color: .purple)
                } else if lang == .yaml || lang == .css {
                    var lookahead = index
                    while lookahead < end && (code[lookahead] == " " || code[lookahead] == "\t") {
                        code.formIndex(after: &lookahead)
                    }
                    if lookahead < end && code[lookahead] == ":" {
                        colorRange(start, index, color: .cyan)
                    }
                } else if let first = slice.first, first.isUppercase, lang != .json && lang != .shell {
                    colorRange(start, index, color: .teal)
                }
                continue
            }

            code.formIndex(after: &index)
        }

        cache.setObject(HighlightCacheEntry(source: code, attributed: attributed), forKey: cacheKey)
        return attributed
    }

    private static func keywords(for language: MarkdownSyntaxLanguage) -> Set<String> {
        switch language {
        case .swift:
            return [
                "actor", "as", "async", "await", "break", "case", "catch", "class", "continue",
                "default", "defer", "do", "else", "enum", "extension", "false", "for", "func",
                "guard", "if", "import", "in", "init", "inout", "is", "let", "mutating", "nil",
                "nonisolated", "private", "protocol", "public", "repeat", "return", "self",
                "Self", "static", "struct", "switch", "throw", "throws", "true", "try",
                "typealias", "var", "where", "while"
            ]
        case .python:
            return [
                "and", "as", "assert", "async", "await", "break", "class", "continue", "def",
                "del", "elif", "else", "except", "False", "finally", "for", "from", "global",
                "if", "import", "in", "is", "lambda", "None", "nonlocal", "not", "or", "pass",
                "raise", "return", "self", "True", "try", "while", "with", "yield"
            ]
        case .javascript:
            return [
                "async", "await", "break", "case", "catch", "class", "const", "continue",
                "default", "delete", "do", "else", "export", "extends", "false", "finally",
                "for", "function", "if", "import", "in", "instanceof", "interface", "let",
                "new", "null", "return", "static", "super", "switch", "this", "throw",
                "true", "try", "type", "typeof", "undefined", "var", "void", "while", "yield"
            ]
        case .rust:
            return [
                "as", "async", "await", "break", "const", "continue", "crate", "else", "enum",
                "extern", "false", "fn", "for", "if", "impl", "in", "let", "loop", "match",
                "mod", "move", "mut", "pub", "ref", "return", "self", "Self", "static", "struct",
                "super", "trait", "true", "type", "unsafe", "use", "where", "while"
            ]
        case .go:
            return [
                "break", "case", "chan", "const", "continue", "default", "defer", "else",
                "fallthrough", "false", "for", "func", "go", "goto", "if", "import", "interface",
                "map", "nil", "package", "range", "return", "select", "struct", "switch", "true",
                "type", "var"
            ]
        case .cLike:
            return [
                "auto", "bool", "break", "case", "catch", "char", "class", "const", "continue",
                "default", "do", "double", "else", "enum", "explicit", "extern", "false", "final",
                "float", "for", "if", "import", "inline", "int", "kernel", "long", "namespace",
                "new", "null", "nullptr", "override", "private", "protected", "public", "return",
                "short", "signed", "sizeof", "static", "struct", "switch", "template", "this",
                "throw", "true", "try", "typedef", "typename", "unsigned", "using", "val", "var",
                "virtual", "void", "volatile", "while"
            ]
        case .sql:
            return [
                "AND", "AS", "ASC", "BY", "CREATE", "DELETE", "DESC", "DISTINCT", "DROP",
                "FALSE", "FROM", "GROUP", "HAVING", "IN", "INDEX", "INNER", "INSERT", "INTO",
                "IS", "JOIN", "LEFT", "LIMIT", "NOT", "NULL", "ON", "OR", "ORDER", "PRIMARY",
                "RIGHT", "SELECT", "SET", "TABLE", "TRUE", "UNION", "UPDATE", "VALUES", "WHERE"
            ]
        case .json:
            return ["true", "false", "null"]
        case .shell:
            return [
                "case", "do", "done", "echo", "elif", "else", "esac", "export", "fi", "for",
                "function", "if", "in", "local", "return", "then", "until", "while"
            ]
        case .html, .css, .yaml:
            return ["true", "false", "null", "important"]
        }
    }
}

enum LocalMLXClipboard {
    static func copy(_ string: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)
        #else
        UIPasteboard.general.string = string
        #endif
    }
}

struct MarkdownArtifactPreviewRequest: Identifiable, Equatable {
    let id = UUID()
    let language: String
    let code: String
}

struct MarkdownMessageView: View {
    let text: String
    var isStreaming: Bool = false
    var onPreviewArtifact: ((MarkdownArtifactPreviewRequest) -> Void)? = nil

    var body: some View {
        let blocks = MarkdownBlockParser.parse(text)
        VStack(alignment: .leading, spacing: 10) {
            if blocks.isEmpty && !text.isEmpty {
                inlineMarkdownText(text)
            } else {
                ForEach(Array(blocks.enumerated()), id: \.element.id) { index, block in
                    let isTailStreaming = isStreaming && index == blocks.count - 1
                    switch block {
                    case .text(_, let content):
                        inlineMarkdownText(content)
                    case .heading(_, let level, let content):
                        headingView(level: level, content: content)
                    case .blockquote(_, let content):
                        blockquoteView(content: content)
                    case .bulletList(_, let ordered, let items):
                        listView(ordered: ordered, items: items)
                    case .divider:
                        Divider()
                            .overlay(LocalMLXTheme.outline)
                            .padding(.vertical, 4)
                    case .mathBlock(_, let latex):
                        mathBlockView(latex: latex)
                    case .code(_, let language, let code, let isClosed):
                        MarkdownCodeBlockView(
                            language: language,
                            code: code,
                            deferHighlighting: isTailStreaming && !isClosed && code.count > 400,
                            onPreviewArtifact: onPreviewArtifact
                        )
                    case .table(_, let headers, let alignments, let rows):
                        MarkdownTableView(headers: headers, alignments: alignments, rows: rows)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func headingView(level: Int, content: String) -> some View {
        let font: Font = switch level {
        case 1: .title2.weight(.bold)
        case 2: .title3.weight(.semibold)
        case 3: .headline
        default: .subheadline.weight(.semibold)
        }
        inlineAttributedText(content)
            .font(font)
            .padding(.top, level <= 2 ? 6 : 2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func blockquoteView(content: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(LocalMLXTheme.accent.opacity(0.65))
                .frame(width: 3)
            inlineAttributedText(content)
                .font(.body)
                .foregroundStyle(.secondary)
                .lineSpacing(4)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 10)
        .background(LocalMLXTheme.subtleFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func listView(ordered: Bool, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(ordered ? "\(index + 1)." : "•")
                        .font(.body.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(minWidth: ordered ? 20 : 12, alignment: .trailing)
                    inlineAttributedText(item)
                        .font(.body)
                        .lineSpacing(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func mathBlockView(latex: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Formula", systemImage: "function")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    LocalMLXClipboard.copy(latex)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption2)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help("Copy LaTeX")
            }
            ScrollView(.horizontal) {
                Text(latex)
                    .font(.system(.callout, design: .serif))
                    .italic()
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 4)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(LocalMLXTheme.subtleFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
        }
    }

    @ViewBuilder
    private func inlineMarkdownText(_ source: String) -> some View {
        inlineAttributedText(source)
            .font(.body)
            .lineSpacing(4.5)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func inlineAttributedText(_ source: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: source,
            options: AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace
            )
        ) {
            return Text(attributed)
        }
        return Text(source)
    }
}

private struct MarkdownCodeBlockView: View {
    let language: String?
    let code: String
    let deferHighlighting: Bool
    let onPreviewArtifact: ((MarkdownArtifactPreviewRequest) -> Void)?

    @State private var copied = false

    private var normalizedLanguage: String? {
        language?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var supportsArtifactPreview: Bool {
        guard let lang = normalizedLanguage else { return false }
        return ["html", "htm", "svg", "mermaid"].contains(lang) && !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var lines: [Substring] {
        code.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Group {
                    if let language, !language.isEmpty {
                        Label(language, systemImage: "chevron.left.forwardslash.chevron.right")
                    } else {
                        Label("Code", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.lowercase)

                Spacer()

                if supportsArtifactPreview, let onPreviewArtifact, let lang = normalizedLanguage {
                    Button {
                        onPreviewArtifact(MarkdownArtifactPreviewRequest(language: lang, code: code))
                    } label: {
                        Label("Preview", systemImage: "eye")
                            .font(.caption2.weight(.medium))
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(LocalMLXTheme.accent)
                    .help("Preview local artifact")
                }

                Button {
                    LocalMLXClipboard.copy(code)
                    copied = true
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.5))
                        copied = false
                    }
                } label: {
                    Label(
                        copied ? "Copied" : "Copy",
                        systemImage: copied ? "checkmark" : "doc.on.doc"
                    )
                    .font(.caption2.weight(.medium))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(copied ? LocalMLXTheme.accent : .secondary)
                .accessibilityLabel("Copy code")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.primary.opacity(0.04))

            Divider()
                .overlay(LocalMLXTheme.outline)

            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    if lines.count >= 3 {
                        Text((1...lines.count).map(String.init).joined(separator: "\n"))
                            .font(.system(.callout, design: .monospaced))
                            .lineSpacing(3)
                            .foregroundStyle(.tertiary)
                            .multilineTextAlignment(.trailing)
                            .accessibilityHidden(true)
                    }

                    Group {
                        if deferHighlighting {
                            Text(code)
                        } else {
                            Text(MarkdownSyntaxHighlighter.highlight(code, language: language))
                        }
                    }
                    .font(.system(.callout, design: .monospaced))
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(12)
            }
            .scrollIndicators(.hidden)
        }
        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
        }
    }
}

private struct MarkdownTableView: View {
    let headers: [String]
    let alignments: [MarkdownTableAlignment]
    let rows: [[String]]

    var body: some View {
        ScrollView(.horizontal) {
            Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    ForEach(Array(headers.enumerated()), id: \.offset) { columnIndex, header in
                        cellText(header, isHeader: true, alignment: alignment(for: columnIndex))
                            .background(Color.primary.opacity(0.055))
                    }
                }

                ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                    Divider()
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { columnIndex, value in
                            cellText(value, isHeader: false, alignment: alignment(for: columnIndex))
                                .background(rowIndex.isMultiple(of: 2) ? Color.clear : Color.primary.opacity(0.02))
                        }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .background(Color.primary.opacity(0.02), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
        }
    }

    private func alignment(for columnIndex: Int) -> Alignment {
        guard columnIndex < alignments.count else { return .leading }
        switch alignments[columnIndex] {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    @ViewBuilder
    private func cellText(_ raw: String, isHeader: Bool, alignment: Alignment) -> some View {
        let content: Text = {
            if let attributed = try? AttributedString(
                markdown: raw,
                options: AttributedString.MarkdownParsingOptions(
                    interpretedSyntax: .inlineOnlyPreservingWhitespace
                )
            ) {
                return Text(attributed)
            }
            return Text(raw)
        }()

        content
            .font(isHeader ? .callout.weight(.semibold) : .callout)
            .textSelection(.enabled)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minWidth: 96, maxWidth: .infinity, alignment: alignment)
    }
}
