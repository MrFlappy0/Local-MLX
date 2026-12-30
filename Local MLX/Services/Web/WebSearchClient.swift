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
    case invalidAddress
    case missingKey(String)
    case keyRefused(String)
    case formatRefused
    case tooManyRequests(String)
    case providerFailed(String, Int)

    var errorDescription: String? {
        switch self {
        case .noResults: localizedString("No web results were found.")
        case .serviceUnavailable: localizedString("The search service is not answering. Try again in a moment.")
        case .invalidAddress:
            localizedString("Enter the address of your SearXNG server in the Web Search settings. It must use HTTPS unless it is on your network.")
        case .missingKey(let provider): localizedString("Add your \(provider) key in the Web Search settings.")
        case .keyRefused(let provider): localizedString("\(provider) refused your key.")
        case .formatRefused:
            localizedString("The SearXNG server refused the request. Its JSON format must be enabled in settings.yml.")
        case .tooManyRequests(let provider):
            localizedString("\(provider) received too many requests. Try again in a moment.")
        case .providerFailed(let provider, let status):
            localizedString("\(provider) answered with HTTP status \(status).")
        }
    }
}

/// Searches with the chosen provider and reads the best pages. DuckDuckGo, the default, falls back
/// to Wikipedia; a provider the user chose is never replaced behind their back.
/// Only the search words leave the device, plus the requests for the pages that are read.
///
/// The entry points are `@concurrent`: a plain nonisolated async function would parse whole
/// pages on the caller's actor, which is the main one.
nonisolated struct WebSearchClient: WebSearching {
    static let resultLimit = 5
    static let pagesToRead = 4
    static let maximumPageBytes = 600_000
    static let maximumPageCharacters = 2_000
    /// How much of a page is looked through for the passages about the question.
    private static let maximumScannedCharacters = 40_000
    private static let maximumAnswerBytes = 2_000_000

    private let session: URLSession
    private let configuration: @Sendable () -> WebSearchConfiguration

    init(
        session: URLSession = WebSearchClient.makeSession(),
        configuration: @escaping @Sendable () -> WebSearchConfiguration = { .current() }
    ) {
        self.session = session
        self.configuration = configuration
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
        let configuration = configuration()
        let sources = configuration.provider == .duckDuckGo
            ? try await freeSources(query, languageCode: languageCode)
            : try await providerSources(query, languageCode: languageCode, configuration: configuration)

        let pages = await pageTexts(at: sources.map(\.url), query: query)
        try Task.checkCancellation()
        return sources.map { source in
            var source = source
            let page = pages[source.url]
            source.reading = page.map { $0.isCut ? .partialPage : .page } ?? .snippet
            source.date = page?.date
            return WebSearchResult(source: source, pageText: page?.text)
        }
    }

    /// DuckDuckGo, then Wikipedia in the language of the question, then in English.
    private func freeSources(_ query: String, languageCode: String) async throws -> [WebSource] {
        var sources: [WebSource] = []
        var failure: Error?
        do {
            sources = try await retryingOnce { try await duckDuckGo(query) }
        } catch {
            try Task.checkCancellation()
            failure = error
        }
        for language in Self.wikipediaLanguages(preferred: languageCode) where sources.isEmpty {
            do {
                sources = try await wikipedia(query, languageCode: language)
            } catch {
                try Task.checkCancellation()
                failure = failure ?? error
            }
        }
        guard !sources.isEmpty else { throw failure ?? WebSearchError.noResults }
        return sources
    }

    private func providerSources(
        _ query: String,
        languageCode: String,
        configuration: WebSearchConfiguration
    ) async throws -> [WebSource] {
        let request = try configuration.request(for: query, languageCode: languageCode, limit: Self.resultLimit)
        // A redirect could carry the key to another server.
        let (bytes, response) = try await session.bytes(for: request, delegate: NoRedirects())
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            bytes.task.cancel()
            throw configuration.error(forStatus: status)
        }
        let answer = try await Self.collect(bytes, maximumBytes: Self.maximumAnswerBytes).data
        let sources = WebSearchParser.providerSources(
            json: answer,
            provider: configuration.provider,
            limit: Self.resultLimit
        )
        guard !sources.isEmpty else { throw WebSearchError.noResults }
        return sources
    }

    @concurrent
    func read(_ links: [URL]) async -> [WebSearchResult] {
        let pages = await withTaskGroup(of: (URL, WebSearchResult?).self) { group in
            for link in links.prefix(Self.pagesToRead) {
                group.addTask {
                    guard let html = try? await page(at: link) else { return (link, nil) }
                    let page = Self.readable(html, maximumCharacters: Self.maximumPageCharacters * 2)
                    guard !page.text.isEmpty else { return (link, nil) }
                    let title = WebSearchParser.title(html: html.text) ?? link.host() ?? link.absoluteString
                    let source = WebSource(
                        title: title,
                        url: link,
                        snippet: String(page.text.replacing("\n", with: " ").prefix(WebSearchParser.maximumSnippetCharacters)),
                        reading: page.isCut ? .partialPage : .page,
                        date: WebPageDate.written(in: html.text)
                    )
                    return (link, WebSearchResult(source: source, pageText: page.text))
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

    /// The text of a downloaded page, and whether something was left out of it.
    static func readable(
        _ html: (text: String, isCut: Bool),
        maximumCharacters: Int,
        query: String = ""
    ) -> (text: String, isCut: Bool) {
        let scanned = max(maximumScannedCharacters, maximumCharacters + 1)
        let text = WebSearchParser.readableText(html: html.text, maximumCharacters: scanned)
        let passages = WebPassages.select(from: text, for: query, maximumCharacters: maximumCharacters)
        return (passages.text, html.isCut || passages.isCut)
    }

    static func wikipediaLanguages(preferred: String) -> [String] {
        let isCode = preferred.allSatisfy(\.isLetter) && (2...3).contains(preferred.count)
        return isCode && preferred != "en" ? [preferred, "en"] : ["en"]
    }

    /// Reads the first pages that answer, a few at a time.
    private func pageTexts(at urls: [URL], query: String) async -> [URL: PageExtract] {
        await withTaskGroup(of: (URL, PageExtract?).self) { group in
            var waiting = urls.makeIterator()
            for url in urls.prefix(Self.pagesToRead) {
                _ = waiting.next()
                group.addTask { (url, await pageText(at: url, query: query)) }
            }
            var texts: [URL: PageExtract] = [:]
            for await (url, text) in group {
                if let text {
                    texts[url] = text
                } else if !Task.isCancelled, let next = waiting.next() {
                    // A page that refuses to be read gives its place to the next result.
                    group.addTask { (next, await pageText(at: next, query: query)) }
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
        let html = try await text(at: components.url!, maximumBytes: Self.maximumPageBytes).text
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
    private func pageText(at url: URL, query: String) async -> PageExtract? {
        guard let html = try? await page(at: url) else { return nil }
        let readable = Self.readable(html, maximumCharacters: Self.maximumPageCharacters, query: query)
        guard !readable.text.isEmpty else { return nil }
        return PageExtract(text: readable.text, isCut: readable.isCut, date: WebPageDate.written(in: html.text))
    }

    /// A page named by a search result or a link: its name must not lead to the local network.
    private func page(at url: URL) async throws -> (text: String, isCut: Bool) {
        guard WebSearchParser.isPublicWebURL(url), let host = url.host(),
              !WebAddressPolicy.resolvesToPrivateAddress(host)
        else { throw URLError(.unsupportedURL) }
        return try await text(at: url, maximumBytes: Self.maximumPageBytes)
    }

    private func text(at url: URL, maximumBytes: Int) async throws -> (text: String, isCut: Bool) {
        let (bytes, response) = try await session.bytes(from: url, delegate: PublicRedirectsOnly())
        try Self.requireSuccess(response)
        let type = response.mimeType ?? "text/html"
        guard let finalURL = response.url, WebSearchParser.isPublicWebURL(finalURL),
              type.hasPrefix("text/") || type == "application/xhtml+xml" else {
            bytes.task.cancel()
            throw URLError(.cannotDecodeContentData)
        }
        let collected = try await Self.collect(bytes, maximumBytes: maximumBytes)
        return (WebSearchParser.decode(collected.data, charset: response.textEncodingName), collected.isCut)
    }

    private static func collect(
        _ bytes: URLSession.AsyncBytes,
        maximumBytes: Int
    ) async throws -> (data: Data, isCut: Bool) {
        var data = Data()
        data.reserveCapacity(64_000)
        for try await byte in bytes {
            data.append(byte)
            if data.count >= maximumBytes {
                bytes.task.cancel()
                return (data, true)
            }
        }
        return (data, false)
    }

    private static func requireSuccess(_ response: URLResponse) throws {
        // DuckDuckGo answers 202 when it wants a human, so only 200 counts.
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw WebSearchError.serviceUnavailable
        }
    }
}

/// What the model is given of one page.
nonisolated private struct PageExtract: Sendable {
    let text: String
    let isCut: Bool
    let date: String?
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

/// The answer must come from the server that was asked.
nonisolated private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
