import Foundation

/// Where searches go. DuckDuckGo needs nothing; the others are the user's own server or key.
nonisolated enum WebSearchProvider: String, CaseIterable, Identifiable, Sendable {
    case duckDuckGo
    case searxng
    case brave
    case tavily

    var id: String { rawValue }

    var name: String {
        switch self {
        case .duckDuckGo: "DuckDuckGo"
        case .searxng: "SearXNG"
        case .brave: "Brave Search"
        case .tavily: "Tavily"
        }
    }

    /// Who receives the search words.
    var recipient: String {
        self == .duckDuckGo ? "DuckDuckGo / Wikipedia" : name
    }

    var needsKey: Bool { self == .brave || self == .tavily }

    var keyPage: URL? {
        switch self {
        case .brave: URL(string: "https://brave.com/search/api/")
        case .tavily: URL(string: "https://app.tavily.com")
        case .duckDuckGo, .searxng: nil
        }
    }
}

nonisolated struct WebSearchConfiguration: Equatable, Sendable {
    static let providerKey = "webSearch.provider"
    static let addressKey = "webSearch.searxngAddress"
    /// Lets the model search when it needs to, without the globe button.
    static let automaticKey = "webSearch.automatic"
    private static let keychainService = "com.theonoel.LocalMLX.webSearch"
    private static let braveLanguages: Set = ["ar", "de", "en", "es", "fr", "hi", "it", "ko", "nl", "pl", "ru", "sv", "tr"]

    var provider = WebSearchProvider.duckDuckGo
    var address = ""
    var apiKey = ""

    static func current() -> WebSearchConfiguration {
        let provider = UserDefaults.standard.string(forKey: providerKey)
            .flatMap(WebSearchProvider.init) ?? .duckDuckGo
        return WebSearchConfiguration(
            provider: provider,
            address: UserDefaults.standard.string(forKey: addressKey) ?? "",
            apiKey: provider.needsKey ? apiKey(for: provider) : ""
        )
    }

    static func apiKey(for provider: WebSearchProvider) -> String {
        KeychainStore.load(service: keychainService, account: provider.rawValue) ?? ""
    }

    static func saveAPIKey(_ key: String, for provider: WebSearchProvider) {
        KeychainStore.save(
            key.trimmingCharacters(in: .whitespacesAndNewlines),
            service: keychainService,
            account: provider.rawValue
        )
    }

    /// The address of a SearXNG server. Plain HTTP is only accepted on this device or its network,
    /// where the search words do not cross the internet.
    static func searxngURL(from address: String) -> URL? {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "https://" + text }
        while text.hasSuffix("/") { text.removeLast() }
        if text.hasSuffix("/search") { text.removeLast("/search".count) }
        guard let url = URL(string: text),
              let host = url.host()?.lowercased(), !host.isEmpty,
              url.user() == nil, url.query() == nil,
              url.scheme == "https" || url.scheme == "http" && isLocal(host)
        else { return nil }
        return url
    }

    private static func isLocal(_ host: String) -> Bool {
        if host == "localhost" || host.hasSuffix(".local") || host == "::1" { return true }
        let numbers = host.split(separator: ".").compactMap { UInt8($0) }
        if numbers.count == 4 { return WebAddressPolicy.isPrivate(numbers) }
        return !host.contains(".") && !host.contains(":")
    }

    /// The request sent to the user's provider. DuckDuckGo is read from its web page instead.
    func request(for query: String, languageCode: String, limit: Int) throws -> URLRequest {
        switch provider {
        case .duckDuckGo:
            throw WebSearchError.serviceUnavailable
        case .searxng:
            guard let base = Self.searxngURL(from: address) else { throw WebSearchError.invalidAddress }
            let url = base.appending(path: "search").appending(queryItems: [
                URLQueryItem(name: "q", value: query),
                URLQueryItem(name: "format", value: "json"),
                URLQueryItem(name: "language", value: languageCode),
            ])
            return URLRequest(url: url)
        case .brave:
            guard !apiKey.isEmpty else { throw WebSearchError.missingKey(provider.name) }
            var items = [
                URLQueryItem(name: "q", value: query),
                URLQueryItem(name: "count", value: String(limit)),
                URLQueryItem(name: "text_decorations", value: "false"),
            ]
            if Self.braveLanguages.contains(languageCode) {
                items.append(URLQueryItem(name: "search_lang", value: languageCode))
            }
            var request = URLRequest(
                url: URL(string: "https://api.search.brave.com/res/v1/web/search")!.appending(queryItems: items)
            )
            request.setValue(apiKey, forHTTPHeaderField: "X-Subscription-Token")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            return request
        case .tavily:
            guard !apiKey.isEmpty else { throw WebSearchError.missingKey(provider.name) }
            var request = URLRequest(url: URL(string: "https://api.tavily.com/search")!)
            request.httpMethod = "POST"
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "max_results": limit])
            return request
        }
    }

    /// What to say when the provider answers with something else than results.
    func error(forStatus status: Int) -> WebSearchError {
        switch status {
        case 401, 403:
            provider == .searxng ? .formatRefused : .keyRefused(provider.name)
        case 429:
            .tooManyRequests(provider.name)
        default:
            .providerFailed(provider.name, status)
        }
    }
}
