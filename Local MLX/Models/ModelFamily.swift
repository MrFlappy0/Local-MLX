import SwiftUI

/// A featured open-weights family. Selecting one searches Hugging Face for its MLX builds.
struct ModelFamily: Identifiable, Hashable {
    enum Capability: String, CaseIterable, Identifiable {
        case recommended, reasoning, tools, vision, compact

        var id: String { rawValue }

        var title: LocalizedStringKey {
            switch self {
            case .recommended: "Recommended"
            case .reasoning: "Thinking"
            case .tools: "Tools"
            case .vision: "Vision"
            case .compact: "Compact"
            }
        }

        var symbol: String {
            switch self {
            case .recommended: "star.fill"
            case .reasoning: "brain"
            case .tools: "wrench.and.screwdriver.fill"
            case .vision: "eye.fill"
            case .compact: "bolt.fill"
            }
        }

        var tint: Color {
            switch self {
            case .recommended: .orange
            case .reasoning: .purple
            case .tools: .blue
            case .vision: .teal
            case .compact: .green
            }
        }
    }

    let name: String
    let query: String
    /// Hugging Face account of the original publisher; its avatar is the family icon.
    let publisher: String
    let summary: LocalizedStringResource
    let tint: Color
    let capabilities: [Capability]

    var id: String { query }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.query == rhs.query }
    func hash(into hasher: inout Hasher) { hasher.combine(query) }

    /// Unified memory below which the family's usual builds do not run comfortably.
    var minimumMemoryGigabytes: Int { query == "gpt-oss" ? 16 : 0 }

    static func available(physicalMemoryBytes: UInt64 = ProcessInfo.processInfo.physicalMemory) -> [ModelFamily] {
        let gigabytes = Int((Double(physicalMemoryBytes) / 1_073_741_824).rounded())
        let fitting = featured.filter { gigabytes >= $0.minimumMemoryGigabytes }
        #if os(iOS)
        // Families with compact builds come first on iPhone and iPad.
        return fitting.filter { $0.capabilities.contains(.compact) }
            + fitting.filter { !$0.capabilities.contains(.compact) }
        #else
        return fitting
        #endif
    }

    static let featured: [ModelFamily] = [
        ModelFamily(name: "Qwen", query: "qwen", publisher: "Qwen", summary: "Versatile multilingual models in many sizes.",
                    tint: .indigo, capabilities: [.recommended, .reasoning, .tools]),
        ModelFamily(name: "Gemma", query: "gemma", publisher: "google", summary: "Google's efficient models, strong on small devices.",
                    tint: .blue, capabilities: [.recommended, .vision, .compact]),
        ModelFamily(name: "gpt-oss", query: "gpt-oss", publisher: "openai", summary: "OpenAI's open-weights reasoning models.",
                    tint: .mint, capabilities: [.reasoning, .tools]),
        ModelFamily(name: "Llama", query: "llama", publisher: "meta-llama", summary: "Meta's widely supported general-purpose models.",
                    tint: .cyan, capabilities: [.tools, .vision]),
        ModelFamily(name: "Mistral", query: "mistral", publisher: "mistralai", summary: "Fast European models for chat and code.",
                    tint: .orange, capabilities: [.tools]),
        ModelFamily(name: "DeepSeek", query: "deepseek", publisher: "deepseek-ai", summary: "Step-by-step reasoning and coding.",
                    tint: .purple, capabilities: [.reasoning]),
        ModelFamily(name: "Phi", query: "phi", publisher: "microsoft", summary: "Microsoft's small models that punch above their size.",
                    tint: .pink, capabilities: [.reasoning, .compact]),
        ModelFamily(name: "Granite", query: "granite", publisher: "ibm-granite", summary: "IBM's models for documents and tools.",
                    tint: .gray, capabilities: [.tools, .compact]),
        ModelFamily(name: "SmolLM", query: "smollm", publisher: "HuggingFaceTB", summary: "Tiny models for instant answers on any device.",
                    tint: .green, capabilities: [.compact]),
        ModelFamily(name: "Bonsai", query: "bonsai", publisher: "prism-ml", summary: "Very low-bit models with a tiny memory footprint.",
                    tint: .brown, capabilities: [.compact]),
        ModelFamily(name: "LFM", query: "lfm", publisher: "LiquidAI", summary: "Liquid AI's fast models for phones and laptops.",
                    tint: .red, capabilities: [.tools, .compact]),
        ModelFamily(name: "GLM", query: "glm", publisher: "zai-org", summary: "Z.ai's models for reasoning, code and tools.",
                    tint: .teal, capabilities: [.reasoning, .tools])
    ]

    /// The family's publisher when the model belongs to one, else the repository owner.
    static func publisher(forRepositoryID repositoryID: String) -> String? {
        if let family = matching(repositoryID: repositoryID) { return family.publisher }
        let parts = repositoryID.split(separator: "/")
        return parts.count == 2 ? String(parts[0]) : nil
    }

    static func matching(repositoryID: String) -> ModelFamily? {
        let name = repositoryID.split(separator: "/").last.map { $0.lowercased() } ?? ""
        // The leftmost family wins: "DeepSeek-R1-Qwen3" is a DeepSeek model built on Qwen.
        return featured
            .compactMap { family in name.range(of: family.query).map { (family, $0.lowerBound) } }
            .min { $0.1 < $1.1 }?.0
    }
}
