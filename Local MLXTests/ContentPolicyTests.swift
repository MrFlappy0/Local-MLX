import Foundation
import Testing

@testable import Local_MLX

@Suite("Content policy")
struct ContentPolicyTests {
    @Test("reports go by email once an address is set")
    func reportsByEmail() {
        #expect(ContentPolicy.reportURL(email: "").host() == "github.com")
        #expect(
            ContentPolicy.reportURL(email: "help@example.com").absoluteString
                == "mailto:help@example.com?subject=Local%20MLX%20report"
        )
    }

    @Test("models without safety limits are recognised by name or tag", arguments: [
        ("someone/Qwen3-8B-abliterated-4bit", [String]()),
        ("someone/Uncensored-Llama", []),
        ("someone/story-model", ["not-for-all-audiences"]),
        ("someone/model", ["NSFW"]),
    ])
    func recognisesUnfiltered(repositoryID: String, tags: [String]) {
        #expect(ContentPolicy.isUnfiltered(repositoryID: repositoryID, tags: tags))
    }

    @Test("a narrow screen also drops the chat suffix")
    func dropsChatSuffixWhenAsked() {
        #expect(ContentPolicy.shortModelName("mlx-community/gemma-3-270m-it-4bit", dropsChatSuffix: true) == "gemma-3-270m")
        #expect(ContentPolicy.shortModelName("a/Llama-3.2-3B-Instruct-4bit", dropsChatSuffix: true) == "Llama-3.2-3B")
        #expect(ContentPolicy.shortModelName("a/Granite-item-4bit", dropsChatSuffix: true) == "Granite-item")
    }

    @Test("ordinary models stay listed")
    func keepsOrdinaryModels() {
        #expect(!ContentPolicy.isUnfiltered(repositoryID: "mlx-community/Qwen3-8B-4bit", tags: ["mlx", "conversational"]))
    }

    @Test("the model searches on its own only with the provider that was agreed to")
    func automaticSearchNeedsAgreement() throws {
        let suite = "ContentPolicyTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: WebSearchConfiguration.automaticKey)
        #expect(!ContentPolicy.searchesWebAutomatically(in: defaults))

        defaults.set(WebSearchProvider.duckDuckGo.rawValue, forKey: ContentPolicy.webSearchConsentKey)
        #expect(ContentPolicy.searchesWebAutomatically(in: defaults))

        defaults.set(WebSearchProvider.brave.rawValue, forKey: WebSearchConfiguration.providerKey)
        #expect(!ContentPolicy.searchesWebAutomatically(in: defaults))
    }

    @Test("short model names drop the owner and the quantization", arguments: [
        ("mlx-community/gemma-3-270m-it-4bit", "gemma-3-270m-it"),
        ("Qwen3-8B-8bit", "Qwen3-8B"),
        ("someone/Qwen3-8B-v2-4bit-mlx", "Qwen3-8B-v2"),
        ("Apple Intelligence", "Apple Intelligence"),
    ])
    func shortensModelNames(name: String, expected: String) {
        #expect(ContentPolicy.shortModelName(name) == expected)
    }
}
