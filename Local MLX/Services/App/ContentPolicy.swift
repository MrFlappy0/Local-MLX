import Foundation

/// What the App Store asks of an app that generates content and offers community models.
nonisolated enum ContentPolicy {
    /// Set once the person has said they are 18 or older and wants these models listed.
    static let showsUnfilteredModelsKey = "localMLX.showsUnfilteredModels"
    /// The web search provider the person agreed to send their messages to.
    static let webSearchConsentKey = "webSearch.consentedProvider"

    /// The address that receives reports. While it is empty, the project's GitHub form is used.
    static let supportEmail = ""

    /// Where a reply or the app can be reported.
    static var reportURL: URL { reportURL(email: supportEmail) }

    static func reportURL(email: String) -> URL {
        var mail = URLComponents()
        mail.scheme = "mailto"
        mail.path = email
        // Only the subject is filled in: nothing from a chat leaves with the message.
        mail.queryItems = [URLQueryItem(name: "subject", value: "Local MLX report")]
        if !email.isEmpty, let url = mail.url { return url }
        return URL(string: "https://github.com/MrFlappy0/Local-MLX/issues/new")!
    }

    /// Words a repository uses to say its safety limits were removed or that it is meant for adults.
    private static let unfilteredMarkers = [
        "abliterated", "uncensored", "nsfw", "porn", "erotic", "hentai", "heretic", "not-for-all-audiences",
    ]

    /// The model searches on its own only once the person agreed to the provider now chosen.
    static func searchesWebAutomatically(in defaults: UserDefaults = .standard) -> Bool {
        let provider = defaults.string(forKey: WebSearchConfiguration.providerKey) ?? WebSearchProvider.duckDuckGo.rawValue
        return defaults.bool(forKey: WebSearchConfiguration.automaticKey)
            && defaults.string(forKey: webSearchConsentKey) == provider
    }

    /// A repository name without its owner and quantization, short enough for the message field.
    static func shortModelName(_ name: String, dropsChatSuffix: Bool = false) -> String {
        let last = name.split(separator: "/").last.map(String.init) ?? name
        var short = last.replacing(/(?i)(?:[-_](?:[2-8]-?bit|bf16|fp16|mlx))+$/, with: "")
        // Where room is very short: nearly every chat model carries this.
        if dropsChatSuffix {
            short = short.replacing(/(?i)[-_](?:it|instruct)(?=$|[-_])/, with: "")
        }
        return short.isEmpty ? name : short
    }

    static func isUnfiltered(repositoryID: String, tags: [String]) -> Bool {
        let texts = ([repositoryID] + tags).map { $0.lowercased() }
        return unfilteredMarkers.contains { marker in texts.contains { $0.contains(marker) } }
    }

    /// Catalog entries to list. Installed models are not concerned.
    static func listed(_ entries: [ModelCatalogEntry], showsUnfiltered: Bool) -> [ModelCatalogEntry] {
        showsUnfiltered ? entries : entries.filter { !isUnfiltered(repositoryID: $0.id, tags: $0.tags) }
    }
}
