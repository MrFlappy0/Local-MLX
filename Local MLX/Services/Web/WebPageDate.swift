import Foundation

/// The day a page says it was last written, so the model can tell old news from new.
nonisolated enum WebPageDate {
    /// Names used by news and documentation sites, the latest change first.
    private static let names = [
        "article:modified_time", "og:updated_time", "dateModified", "article:published_time", "datePublished",
    ]

    /// `yyyy-MM-dd`, from the meta tags or the structured data of the page.
    static func written(in html: String) -> String? {
        // Each tag is cut out first, with a bounded length: patterns that run across a whole page
        // take hours on unclosed tags written to stall them.
        let tags = html.matches(of: /<[mM][eE][tT][aA]\b[^<>]{0,1000}>/).map { String($0.output) }
        for name in names {
            let marker = "[\"']\(name)[\"']"
            if let tag = tags.first(where: { firstGroup(of: "(\(marker))", in: $0) != nil }),
               let day = firstGroup(of: "content=[\"'](\\d{4}-\\d{2}-\\d{2})", in: tag) {
                return day
            }
            // "name": "2026-01-31…"
            if let day = firstGroup(of: "\"\(name)\"\\s{0,20}:\\s{0,20}\"(\\d{4}-\\d{2}-\\d{2})", in: html) {
                return day
            }
        }
        return nil
    }

    private static func firstGroup(of pattern: String, in text: String) -> String? {
        guard let regex = try? Regex(pattern, as: (Substring, Substring).self),
              let match = text.firstMatch(of: regex.ignoresCase())
        else { return nil }
        return String(match.output.1)
    }
}
