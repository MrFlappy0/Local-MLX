import Foundation
import Testing
@testable import Local_MLX

@Suite("A search reads the pages it finds")
struct WebClientReadingTests {
    @Test("the model receives the text and date of the page, not only the snippet")
    func readsPages() async throws {
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [StubbedWeb.self]
        let client = WebSearchClient(
            session: URLSession(configuration: session),
            configuration: { WebSearchConfiguration() }
        )

        let results = try await client.search("release date", languageCode: "en")

        let result = try #require(results.first)
        #expect(result.pageText?.contains("The release date is 12 March 2027.") == true)
        #expect(result.source.date == "2026-11-05")
        #expect(result.source.reading == .page)
    }
}

/// Answers the search and the page it lists without touching the network.
nonisolated private final class StubbedWeb: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url,
              let response = HTTPURLResponse(
                  url: url,
                  statusCode: 200,
                  httpVersion: nil,
                  headerFields: ["Content-Type": "text/html; charset=utf-8"]
              )
        else { return }
        let html = url.host() == "html.duckduckgo.com"
            ? """
            <a class="result__a" href="https://example.org/news">Product news</a>
            <a class="result__snippet">A short teaser.</a>
            """
            : """
            <html><head><meta property="article:published_time" content="2026-11-05T10:00:00Z"></head>
            <body><p>The release date is 12 March 2027.</p></body></html>
            """
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(html.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
