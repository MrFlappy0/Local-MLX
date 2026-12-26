import Foundation

nonisolated protocol WebSearching: Sendable {
    func search(_ query: String, languageCode: String) async throws -> [WebSearchResult]
    /// Reads pages the user linked to. A page that cannot be read is left out.
    func read(_ links: [URL]) async -> [WebSearchResult]
}

nonisolated extension WebSearching {
    func read(_ links: [URL]) async -> [WebSearchResult] { [] }
}

nonisolated enum WebSearchError: LocalizedError {
    case noResults
    case serviceUnavailable

    var errorDescription: String? {
        switch self {
        case .noResults: localizedString("No web results were found.")
        case .serviceUnavailable: localizedString("The search service is not answering. Try again in a moment.")
        }
    }
}

/// Searches DuckDuckGo, falls back to Wikipedia, and reads the best pages.
/// Only the search words leave the device, plus the requests for the pages that are read.
///
/// The entry points are `@concurrent`: a plain nonisolated async function would parse whole
/// pages on the caller's actor, which is the main one.
nonisolated struct WebSearchClient: WebSearching {
    static let resultLimit = 5
    static let pagesToRead = 3
    static let maximumPageBytes = 600_000
    static let maximumPageCharacters = 2_600

    private let session: URLSession

    init(session: URLSession = WebSearchClient.makeSession()) {
        self.session = session
    }

    private static func makeSession() -> URLSession {
        // No cookies or cache: searches leave no trace on disk.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 15
        configuration.httpAdditionalHeaders = ["User-Agent": "LocalMLX/1.0"]
        return URLSession(configuration: configuration)
    }

    @concurrent
    func search(_ query: String, languageCode: String) async throws -> [WebSearchResult] {
        var sources: [WebSource] = []
        var failure: Error?
        do {
            sources = try await retryingOnce { try await duckDuckGo(query) }
        } catch {
            try Task.checkCancellation()
            failure = error
        }
        // Wikipedia in the language of the question, then in English.
        for language in Self.wikipediaLanguages(preferred: languageCode) where sources.isEmpty {
            do {
                sources = try await wikipedia(query, languageCode: language)
            } catch {
                try Task.checkCancellation()
                failure = failure ?? error
            }
        }
        guard !sources.isEmpty else { throw failure ?? WebSearchError.noResults }

        let pageTexts = await pageTexts(at: sources.map(\.url))
        try Task.checkCancellation()
        return sources.map { WebSearchResult(source: $0, pageText: pageTexts[$0.url]) }
    }

    @concurrent
    func read(_ links: [URL]) async -> [WebSearchResult] {
        let pages = await withTaskGroup(of: (URL, WebSearchResult?).self) { group in
            for link in links.prefix(Self.pagesToRead) {
                group.addTask {
                    guard let html = try? await page(at: link) else { return (link, nil) }
                    let text = WebSearchParser.readableText(html: html, maximumCharacters: Self.maximumPageCharacters * 2)
                    guard !text.isEmpty else { return (link, nil) }
                    let title = WebSearchParser.title(html: html) ?? link.host() ?? link.absoluteString
                    let source = WebSource(
                        title: title,
                        url: link,
                        snippet: String(text.prefix(WebSearchParser.maximumSnippetCharacters))
                    )
                    return (link, WebSearchResult(source: source, pageText: text))
                }
            }
            var found: [URL: WebSearchResult] = [:]
            for await (link, result) in group {
                found[link] = result
            }
            return found
        }
        return links.compactMap { pages[$0] }
    }

    static func wikipediaLanguages(preferred: String) -> [String] {
        let isCode = preferred.allSatisfy(\.isLetter) && (2...3).contains(preferred.count)
        return isCode && preferred != "en" ? [preferred, "en"] : ["en"]
    }

    /// Reads the first pages that answer, a few at a time.
    private func pageTexts(at urls: [URL]) async -> [URL: String] {
        await withTaskGroup(of: (URL, String?).self) { group in
            var waiting = urls.makeIterator()
            for url in urls.prefix(Self.pagesToRead) {
                _ = waiting.next()
                group.addTask { (url, await pageText(at: url)) }
            }
            var texts: [URL: String] = [:]
            for await (url, text) in group {
                if let text {
                    texts[url] = text
                } else if !Task.isCancelled, let next = waiting.next() {
                    // A page that refuses to be read gives its place to the next result.
                    group.addTask { (next, await pageText(at: next)) }
                }
            }
            return texts
        }
    }

    private func retryingOnce<Value: Sendable>(_ request: () async throws -> Value) async throws -> Value {
        do {
            return try await request()
        } catch let error as URLError where [.timedOut, .networkConnectionLost, .dnsLookupFailed].contains(error.code) {
            try await Task.sleep(for: .milliseconds(600))
            return try await request()
        }
    }

    private func duckDuckGo(_ query: String) async throws -> [WebSource] {
        var components = URLComponents(string: "https://html.duckduckgo.com/html/")!
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        let html = try await text(at: components.url!, maximumBytes: Self.maximumPageBytes)
        return WebSearchParser.duckDuckGoSources(html: html, limit: Self.resultLimit)
    }

    private func wikipedia(_ query: String, languageCode: String) async throws -> [WebSource] {
        var components = URLComponents(string: "https://\(languageCode).wikipedia.org/w/api.php")!
        components.queryItems = [
            URLQueryItem(name: "action", value: "query"),
            URLQueryItem(name: "generator", value: "search"),
            URLQueryItem(name: "gsrsearch", value: query),
            URLQueryItem(name: "gsrlimit", value: String(Self.resultLimit)),
            URLQueryItem(name: "prop", value: "extracts|info"),
            URLQueryItem(name: "exintro", value: "1"),
            URLQueryItem(name: "explaintext", value: "1"),
            URLQueryItem(name: "exlimit", value: String(Self.resultLimit)),
            URLQueryItem(name: "inprop", value: "url"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "formatversion", value: "2")
        ]
        let (data, response) = try await session.data(from: components.url!)
        try Self.requireSuccess(response)
        return WebSearchParser.wikipediaSources(json: data, limit: Self.resultLimit)
    }

    /// Best effort: a page that cannot be read leaves only its snippet.
    private func pageText(at url: URL) async -> String? {
        guard let html = try? await page(at: url) else { return nil }
        let readable = WebSearchParser.readableText(html: html, maximumCharacters: Self.maximumPageCharacters)
        return readable.isEmpty ? nil : readable
    }

    /// A page named by a search result or a link: its name must not lead to the local network.
    private func page(at url: URL) async throws -> String {
        guard WebSearchParser.isPublicWebURL(url), let host = url.host(),
              !WebAddressPolicy.resolvesToPrivateAddress(host)
        else { throw URLError(.unsupportedURL) }
        return try await text(at: url, maximumBytes: Self.maximumPageBytes)
    }

    private func text(at url: URL, maximumBytes: Int) async throws -> String {
        let (bytes, response) = try await session.bytes(from: url, delegate: PublicRedirectsOnly())
        try Self.requireSuccess(response)
        let type = response.mimeType ?? "text/html"
        guard let finalURL = response.url, WebSearchParser.isPublicWebURL(finalURL),
              type.hasPrefix("text/") || type == "application/xhtml+xml" else {
            bytes.task.cancel()
            throw URLError(.cannotDecodeContentData)
        }
        var data = Data()
        data.reserveCapacity(64_000)
        for try await byte in bytes {
            data.append(byte)
            if data.count >= maximumBytes {
                bytes.task.cancel()
                break
            }
        }
        return WebSearchParser.decode(data, charset: response.textEncodingName)
    }

    private static func requireSuccess(_ response: URLResponse) throws {
        // DuckDuckGo answers 202 when it wants a human, so only 200 counts.
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw WebSearchError.serviceUnavailable
        }
    }
}

/// A redirect must never lead to this device or the local network.
nonisolated private final class PublicRedirectsOnly: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        let isAllowed = request.url.map { url in
            WebSearchParser.isPublicWebURL(url)
                && url.host().map { !WebAddressPolicy.resolvesToPrivateAddress($0) } == true
        }
        completionHandler(isAllowed == true ? request : nil)
    }
}
