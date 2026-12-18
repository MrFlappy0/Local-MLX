import os
import SwiftUI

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
    private static let cacheLock = OSAllocatedUnfairLock(initialState: [String: HighlightCacheEntry]())

    /// Linear O(L) syntax highlighter using incremental `String.Index` traversal and bounded caching.
    static func highlight(_ code: String, language: String?) -> AttributedString {
        guard !code.isEmpty else { return AttributedString() }
        guard let lang = MarkdownSyntaxLanguage(fenceTag: language) else {
            return AttributedString(code)
        }

        let cacheKey = "\(lang.rawValue)|\(code.hashValue)|\(code.utf8.count)"
        if let cached = cacheLock.withLock({ $0[cacheKey] }), cached.source == code {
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

        let entry = HighlightCacheEntry(source: code, attributed: attributed)
        cacheLock.withLock { store in
            if store.count >= 256 {
                store.removeAll(keepingCapacity: true)
            }
            store[cacheKey] = entry
        }
        return attributed
    }

    private static let swiftKeywords: Set<String> = [
        "actor", "as", "async", "await", "break", "case", "catch", "class", "continue",
        "default", "defer", "do", "else", "enum", "extension", "false", "for", "func",
        "guard", "if", "import", "in", "init", "inout", "is", "let", "mutating", "nil",
        "nonisolated", "private", "protocol", "public", "repeat", "return", "self",
        "Self", "static", "struct", "switch", "throw", "throws", "true", "try",
        "typealias", "var", "where", "while"
    ]
    private static let pythonKeywords: Set<String> = [
        "and", "as", "assert", "async", "await", "break", "class", "continue", "def",
        "del", "elif", "else", "except", "False", "finally", "for", "from", "global",
        "if", "import", "in", "is", "lambda", "None", "nonlocal", "not", "or", "pass",
        "raise", "return", "self", "True", "try", "while", "with", "yield"
    ]
    private static let javascriptKeywords: Set<String> = [
        "async", "await", "break", "case", "catch", "class", "const", "continue",
        "default", "delete", "do", "else", "export", "extends", "false", "finally",
        "for", "function", "if", "import", "in", "instanceof", "interface", "let",
        "new", "null", "return", "static", "super", "switch", "this", "throw",
        "true", "try", "type", "typeof", "undefined", "var", "void", "while", "yield"
    ]
    private static let rustKeywords: Set<String> = [
        "as", "async", "await", "break", "const", "continue", "crate", "else", "enum",
        "extern", "false", "fn", "for", "if", "impl", "in", "let", "loop", "match",
        "mod", "move", "mut", "pub", "ref", "return", "self", "Self", "static", "struct",
        "super", "trait", "true", "type", "unsafe", "use", "where", "while"
    ]
    private static let goKeywords: Set<String> = [
        "break", "case", "chan", "const", "continue", "default", "defer", "else",
        "fallthrough", "false", "for", "func", "go", "goto", "if", "import", "interface",
        "map", "nil", "package", "range", "return", "select", "struct", "switch", "true",
        "type", "var"
    ]
    private static let cLikeKeywords: Set<String> = [
        "auto", "bool", "break", "case", "catch", "char", "class", "const", "continue",
        "default", "do", "double", "else", "enum", "explicit", "extern", "false", "final",
        "float", "for", "if", "import", "inline", "int", "kernel", "long", "namespace",
        "new", "null", "nullptr", "override", "private", "protected", "public", "return",
        "short", "signed", "sizeof", "static", "struct", "switch", "template", "this",
        "throw", "true", "try", "typedef", "typename", "unsigned", "using", "val", "var",
        "virtual", "void", "volatile", "while"
    ]
    private static let sqlKeywords: Set<String> = [
        "AND", "AS", "ASC", "BY", "CREATE", "DELETE", "DESC", "DISTINCT", "DROP",
        "FALSE", "FROM", "GROUP", "HAVING", "IN", "INDEX", "INNER", "INSERT", "INTO",
        "IS", "JOIN", "LEFT", "LIMIT", "NOT", "NULL", "ON", "OR", "ORDER", "PRIMARY",
        "RIGHT", "SELECT", "SET", "TABLE", "TRUE", "UNION", "UPDATE", "VALUES", "WHERE"
    ]
    private static let jsonKeywords: Set<String> = ["true", "false", "null"]
    private static let shellKeywords: Set<String> = [
        "case", "do", "done", "echo", "elif", "else", "esac", "export", "fi", "for",
        "function", "if", "in", "local", "return", "then", "until", "while"
    ]
    private static let markupKeywords: Set<String> = ["true", "false", "null", "important"]

    private static func keywords(for language: MarkdownSyntaxLanguage) -> Set<String> {
        switch language {
        case .swift: swiftKeywords
        case .python: pythonKeywords
        case .javascript: javascriptKeywords
        case .rust: rustKeywords
        case .go: goKeywords
        case .cLike: cLikeKeywords
        case .sql: sqlKeywords
        case .json: jsonKeywords
        case .shell: shellKeywords
        case .html, .css, .yaml: markupKeywords
        }
    }
}
