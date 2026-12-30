import Foundation

/// A web page used to answer a message, kept with the prompt so it can be shown and reopened.
nonisolated struct WebSource: Codable, Equatable, Hashable, Identifiable, Sendable {
    let title: String
    let url: URL
    let snippet: String
    /// How much of the page the model was given. Absent in chats saved before it was recorded.
    var reading: WebPageReading? = nil
    /// `yyyy-MM-dd`, when the page says when it was written.
    var date: String? = nil

    var id: URL { url }

    /// The site name, without a leading "www.".
    var siteName: String {
        let host = url.host() ?? url.absoluteString
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

nonisolated enum WebPageReading: String, Codable, Sendable {
    /// All the readable text of the page.
    case page
    /// The page was too long: only its beginning, or the passages about the question.
    case partialPage
    /// The page was not read: only what the search engine quoted.
    case snippet
}

/// A source and the longer text read from its page, which is used once and not stored.
nonisolated struct WebSearchResult: Equatable, Sendable {
    let source: WebSource
    var pageText: String?
}
