import Foundation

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
        parseReportingSettledLines(source).blocks
    }

    /// Also returns how many leading lines can never change what follows: those up to the last
    /// blank line met outside any code or math block.
    static func parseReportingSettledLines(_ source: String) -> (blocks: [MarkdownBlock], settledLines: Int) {
        guard !source.isEmpty else { return ([], 0) }

        var settledLines = 0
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

            // The last line may still be growing, so it never settles.
            if trimmed.isEmpty, lineIndex < lines.count - 1 {
                settledLines = lineIndex + 1
            }
            currentTextLines.append(line)
            lineIndex += 1
        }

        if inCodeBlock {
            flushCode(isClosed: false)
        } else {
            flushText()
        }

        return (blocks, settledLines)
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

/// Parses a reply as it grows: what comes before the last settled line is parsed only once.
nonisolated struct IncrementalMarkdownParser {
    private var settledText = ""
    private var settledBlocks: [MarkdownBlock] = []

    mutating func blocks(for source: String) -> [MarkdownBlock] {
        if !source.utf8.starts(with: settledText.utf8) {
            settledText = ""
            settledBlocks = []
        }
        var rest = String(Substring(source.utf8.dropFirst(settledText.utf8.count)))
        var tail = MarkdownBlockParser.parseReportingSettledLines(rest)
        if tail.settledLines > 0 {
            var cut = rest.startIndex
            for _ in 0..<tail.settledLines {
                guard let newline = rest[cut...].firstIndex(where: \.isNewline) else { break }
                cut = rest.index(after: newline)
            }
            let settled = String(rest[..<cut])
            settledBlocks = Self.joined(settledBlocks, MarkdownBlockParser.parse(settled))
            settledText += settled
            rest = String(rest[cut...])
            tail = MarkdownBlockParser.parseReportingSettledLines(rest)
        }
        return Self.joined(settledBlocks, tail.blocks)
    }

    /// Numbers the second part after the first, and reunites the paragraphs a cut separated.
    private static func joined(_ first: [MarkdownBlock], _ second: [MarkdownBlock]) -> [MarkdownBlock] {
        var result = first
        var rest = second[...]
        if case .text(let id, let start)? = result.last, case .text(_, let end)? = rest.first {
            result[result.count - 1] = .text(id: id, content: start + "\n\n" + end)
            rest = rest.dropFirst()
        }
        for block in rest {
            result.append(block.numbered(result.count))
        }
        return result
    }
}

private extension MarkdownBlock {
    nonisolated func numbered(_ id: Int) -> MarkdownBlock {
        switch self {
        case .text(_, let content): .text(id: id, content: content)
        case .heading(_, let level, let content): .heading(id: id, level: level, content: content)
        case .blockquote(_, let content): .blockquote(id: id, content: content)
        case .bulletList(_, let ordered, let items): .bulletList(id: id, ordered: ordered, items: items)
        case .divider: .divider(id: id)
        case .mathBlock(_, let latex): .mathBlock(id: id, latex: latex)
        case .code(_, let language, let code, let isClosed): .code(id: id, language: language, code: code, isClosed: isClosed)
        case .table(_, let headers, let alignments, let rows): .table(id: id, headers: headers, alignments: alignments, rows: rows)
        }
    }
}
