import Foundation

/// Fetches a public model card and reduces it to plain Markdown.
nonisolated enum ModelReadmeLoader {
    static let maximumBytes = 400_000
    static let maximumCharacters = 8_000

    static func load(repositoryID: String, revision: String) async -> String? {
        guard ModelCenterCatalogPolicy.isSafeRepositoryID(repositoryID),
              !revision.contains("/"), !revision.contains(".."),
              let url = URL(string: "https://huggingface.co/\(repositoryID)/resolve/")?
                .appending(path: revision)
                .appending(path: "README.md"),
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              data.count <= maximumBytes,
              let text = String(data: data, encoding: .utf8)
        else { return nil }
        let cleaned = clean(text)
        return cleaned.isEmpty ? nil : cleaned
    }

    /// Drops the YAML front matter, HTML tags and images: the card must not trigger further requests.
    static func clean(_ markdown: String) -> String {
        var text = markdown.replacingOccurrences(of: "\r\n", with: "\n")
        if text.hasPrefix("---\n"),
           let end = text.range(of: "\n---\n", range: text.index(text.startIndex, offsetBy: 3)..<text.endIndex) {
            text = String(text[end.upperBound...])
        }
        for pattern in [#"!\[[^\]]*\]\([^)]*\)"#, #"!\[[^\]]*\]\[[^\]]*\]"#, #"<!--[\s\S]*?-->"#, #"</?[a-zA-Z][^>]*>"#] {
            text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        text = text.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.count > maximumCharacters ? String(text.prefix(maximumCharacters)) + "…" : text
    }
}
