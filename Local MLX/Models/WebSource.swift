import Foundation

/// A web page used to answer a message, kept with the prompt so it can be shown and reopened.
nonisolated struct WebSource: Codable, Equatable, Hashable, Identifiable, Sendable {
    let title: String
    let url: URL
    let snippet: String

    var id: URL { url }

    /// The site name, without a leading "www.".
    var siteName: String {
        let host = url.host() ?? url.absoluteString
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

/// A source and the longer text read from its page, which is used once and not stored.
nonisolated struct WebSearchResult: Equatable, Sendable {
    let source: WebSource
    var pageText: String?
}
