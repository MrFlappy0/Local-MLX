import Foundation

nonisolated protocol WebSearching: Sendable {
    func search(_ query: String, languageCode: String) async throws -> [WebSearchResult]
}

nonisolated enum WebSearchError: LocalizedError {
    case noResults

    var errorDescription: String? {
        localizedString("No web results were found.")
    }
}

/// Searches DuckDuckGo, falls back to Wikipedia, and reads the best pages.
/// Only the search words leave the device, plus the requests for the pages that are read.
nonisolated struct WebSearchClient: WebSearching {
    static let resultLimit = 5
    static let pagesToRead = 2
    static let maximumPageBytes = 600_000
    static let maximumPageCharacters = 2_000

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

    func search(_ query: String, languageCode: String) async throws -> [WebSearchResult] {
        var sources: [WebSource] = []
        var failure: Error?
        do {
            sources = try await duckDuckGo(query)
        } catch {
            try Task.checkCancellation()
            failure = error
        }
        if sources.isEmpty {
            do {
                sources = try await wikipedia(query, languageCode: languageCode)
            } catch {
                try Task.checkCancellation()
                throw failure ?? error
            }
        }
        guard !sources.isEmpty else { throw failure ?? WebSearchError.noResults }

        let pageTexts = await withTaskGroup(of: (URL, String?).self) { group in
            for source in sources.prefix(Self.pagesToRead) {
                group.addTask { (source.url, await pageText(at: source.url)) }
            }
            var texts: [URL: String] = [:]
            for await (url, text) in group {
                texts[url] = text
            }
            return texts
        }
        try Task.checkCancellation()
        return sources.map { WebSearchResult(source: $0, pageText: pageTexts[$0.url]) }
    }

    private func duckDuckGo(_ query: String) async throws -> [WebSource] {
        var components = URLComponents(string: "https://html.duckduckgo.com/html/")!
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        let html = try await text(at: components.url!, maximumBytes: Self.maximumPageBytes)
        return WebSearchParser.duckDuckGoSources(html: html, limit: Self.resultLimit)
    }

    private func wikipedia(_ query: String, languageCode: String) async throws -> [WebSource] {
        let language = languageCode.allSatisfy(\.isLetter) && (2...3).contains(languageCode.count) ? languageCode : "en"
        var components = URLComponents(string: "https://\(language).wikipedia.org/w/api.php")!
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
        guard let html = try? await text(at: url, maximumBytes: Self.maximumPageBytes) else { return nil }
        let readable = WebSearchParser.readableText(html: html, maximumCharacters: Self.maximumPageCharacters)
        return readable.isEmpty ? nil : readable
    }

    private func text(at url: URL, maximumBytes: Int) async throws -> String {
        let (bytes, response) = try await session.bytes(from: url, delegate: PublicRedirectsOnly())
        try Self.requireSuccess(response)
        guard let finalURL = response.url, WebSearchParser.isPublicWebURL(finalURL),
              response.mimeType?.hasPrefix("text/") != false else {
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
        return String(decoding: data, as: UTF8.self)
    }

    private static func requireSuccess(_ response: URLResponse) throws {
        // DuckDuckGo answers 202 when it wants a human, so only 200 counts.
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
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
        completionHandler(request.url.map(WebSearchParser.isPublicWebURL) == true ? request : nil)
    }
}
