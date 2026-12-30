import Foundation

/// Reads search results and page text. Everything parsed here is untrusted.
nonisolated enum WebSearchParser {
    static let maximumSnippetCharacters = 400
    static let maximumTitleCharacters = 200
    private static let minimumMainCharacters = 200

    /// Results of the DuckDuckGo HTML page, without its advertisements.
    static func duckDuckGoSources(html: String, limit: Int) -> [WebSource] {
        let titles = html.matches(of: /class="result__a"[^>]*?href="([^"]+)"[^>]*>(.*?)<\/a>/.dotMatchesNewlines())
        var sources: [WebSource] = []
        var seen: Set<URL> = []
        for (index, match) in titles.enumerated() {
            guard sources.count < limit else { break }
            let end = index + 1 < titles.count ? titles[index + 1].range.lowerBound : html.endIndex
            guard let url = destination(of: String(match.output.1)), isPublicWebURL(url), seen.insert(url).inserted else { continue }
            let block = html[match.range.upperBound..<end]
            let snippet = block.firstMatch(of: /class="result__snippet"[^>]*>(.*?)<\/a>/.dotMatchesNewlines())
                .map { plainText(String($0.output.1)) } ?? ""
            let title = plainText(String(match.output.2))
            guard !title.isEmpty else { continue }
            sources.append(WebSource(title: title, url: url, snippet: String(snippet.prefix(maximumSnippetCharacters))))
        }
        return sources
    }

    /// Results of a SearXNG, Brave Search or Tavily answer in JSON.
    static func providerSources(json: Data, provider: WebSearchProvider, limit: Int) -> [WebSource] {
        let answer = try? JSONSerialization.jsonObject(with: json) as? [String: Any]
        let results = provider == .brave
            ? (answer?["web"] as? [String: Any])?["results"]
            : answer?["results"]
        var seen: Set<URL> = []
        var sources: [WebSource] = []
        for result in results as? [[String: Any]] ?? [] {
            guard sources.count < limit,
                  let address = result["url"] as? String, let url = URL(string: address),
                  isPublicWebURL(url), seen.insert(url).inserted
            else { continue }
            let title = plainText(result["title"] as? String ?? "")
            guard !title.isEmpty else { continue }
            let snippet = plainText((result[provider == .brave ? "description" : "content"] as? String) ?? "")
            sources.append(WebSource(
                title: String(title.prefix(maximumTitleCharacters)),
                url: url,
                snippet: String(snippet.prefix(maximumSnippetCharacters))
            ))
        }
        return sources
    }

    /// Results of a Wikipedia `generator=search` query with plain-text introductions.
    static func wikipediaSources(json: Data, limit: Int) -> [WebSource] {
        struct Response: Decodable {
            struct Query: Decodable { let pages: [Page] }
            struct Page: Decodable {
                let title: String
                let index: Int?
                let extract: String?
                let fullurl: URL?
            }
            let query: Query?
        }
        guard let pages = try? JSONDecoder().decode(Response.self, from: json).query?.pages else { return [] }
        return pages
            .sorted { ($0.index ?? .max) < ($1.index ?? .max) }
            .compactMap { page in
                guard let url = page.fullurl, isPublicWebURL(url) else { return nil }
                let snippet = (page.extract ?? "").replacing("\n", with: " ")
                return WebSource(title: page.title, url: url, snippet: String(snippet.prefix(maximumSnippetCharacters * 2)))
            }
            .prefix(limit)
            .map { $0 }
    }

    /// The readable text of a page, one block per line: scripts, styles, navigation and tags removed.
    static func readableText(html: String, maximumCharacters: Int) -> String {
        var body = html
        for tag in ["script", "style", "noscript", "svg", "head", "nav", "footer", "form", "aside"] {
            guard let pattern = try? Regex("<\(tag)\\b[^>]*>.*?</\(tag)>") else { continue }
            body = body.replacing(pattern.dotMatchesNewlines().ignoresCase(), with: " ")
        }
        // The main part of the page, when it is marked and long enough, leaves out the menus.
        for tag in ["article", "main"] {
            guard let pattern = try? Regex("<\(tag)\\b[^>]*>(.*)</\(tag)>", as: (Substring, Substring).self),
                  let match = body.firstMatch(of: pattern.dotMatchesNewlines().ignoresCase())
            else { continue }
            let text = blockText(String(match.output.1))
            if text.count >= minimumMainCharacters {
                return String(text.prefix(maximumCharacters))
            }
        }
        return String(blockText(body).prefix(maximumCharacters))
    }

    /// Plain text that keeps paragraphs, list items and table rows on their own lines.
    private static func blockText(_ html: String) -> String {
        html.split(separator: /<\/?(?:p|div|li|tr|h[1-6]|br|section|ul|ol|table|blockquote|pre)\b[^>]*>/.ignoresCase())
            .map { plainText(String($0)) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    static func title(html: String) -> String? {
        guard let match = html.firstMatch(of: /<title[^>]*>(.*?)<\/title>/.dotMatchesNewlines().ignoresCase())
        else { return nil }
        let title = plainText(String(match.output.1))
        return title.isEmpty ? nil : String(title.prefix(maximumTitleCharacters))
    }

    /// The page in the encoding it declares, else UTF-8, else Latin-1 for older pages.
    static func decode(_ data: Data, charset: String?) -> String {
        if let charset {
            let encoding = CFStringConvertIANACharSetNameToEncoding(charset as CFString)
            if encoding != kCFStringEncodingInvalidId,
               let text = String(data: data, encoding: String.Encoding(
                   rawValue: CFStringConvertEncodingToNSStringEncoding(encoding))) {
                return text
            }
        }
        if let text = String(data: data, encoding: .utf8) { return text }
        // A page cut at the size limit may end inside a character.
        let lossy = String(decoding: data, as: UTF8.self)
        let damaged = lossy.unicodeScalars.lazy.filter { $0 == "\u{FFFD}" }.count
        return damaged > 8 ? String(data: data, encoding: .isoLatin1) ?? lossy : lossy
    }

    /// Only ordinary public web addresses are opened or shown.
    static func isPublicWebURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              var host = url.host(percentEncoded: false)?.lowercased() else { return false }
        while host.hasSuffix(".") { host.removeLast() }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        // One label covers localhost and IPv4 written as a single number.
        guard labels.count > 1, let last = labels.last, !host.contains(":") else { return false }
        // No public domain ends in a number: this is an IPv4 address, shortened or in hexadecimal.
        if last.allSatisfy(\.isNumber) || last.hasPrefix("0x") { return false }
        return !["local", "localhost", "internal", "lan", "arpa"].contains(last)
    }

    /// DuckDuckGo wraps each result in a redirect whose `uddg` item is the real address.
    private static func destination(of href: String) -> URL? {
        var value = decodingEntities(href)
        if value.hasPrefix("//") { value = "https:" + value }
        guard let components = URLComponents(string: value) else { return nil }
        let isRedirect = components.host?.hasSuffix("duckduckgo.com") == true
        guard isRedirect else { return components.url }
        guard components.path == "/l/",
              let target = components.queryItems?.first(where: { $0.name == "uddg" })?.value,
              let url = URL(string: target),
              url.host()?.hasSuffix("duckduckgo.com") == false
        else { return nil }
        return url
    }

    static func plainText(_ html: String) -> String {
        let stripped = html.replacing(/<[^>]*>/, with: " ")
        return decodingEntities(stripped)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .replacing(/\ ([.,;:!?])/) { String($0.output.1) }
    }

    private static func decodingEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        let named = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " "]
        return text.replacing(/&(#x?[0-9A-Fa-f]+|[a-z]+);/) { match in
            let entity = String(match.output.1)
            if let value = named[entity] { return value }
            guard entity.hasPrefix("#") else { return String(match.output.0) }
            let digits = entity.dropFirst()
            let code = digits.first == "x" || digits.first == "X"
                ? UInt32(digits.dropFirst(), radix: 16)
                : UInt32(digits)
            return code.flatMap(Unicode.Scalar.init).map { String($0) } ?? String(match.output.0)
        }
    }
}
