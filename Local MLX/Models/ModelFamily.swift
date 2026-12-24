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
    let summary: LocalizedStringResource
    let tint: Color
    let capabilities: [Capability]

    var id: String { query }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.query == rhs.query }
    func hash(into hasher: inout Hasher) { hasher.combine(query) }

    static let featured: [ModelFamily] = [
        ModelFamily(name: "Qwen", query: "qwen", summary: "Versatile multilingual models in many sizes.",
                    tint: .indigo, capabilities: [.recommended, .reasoning, .tools]),
        ModelFamily(name: "Gemma", query: "gemma", summary: "Google's efficient models, strong on small devices.",
                    tint: .blue, capabilities: [.recommended, .vision, .compact]),
        ModelFamily(name: "gpt-oss", query: "gpt-oss", summary: "OpenAI's open-weights reasoning models.",
                    tint: .mint, capabilities: [.reasoning, .tools]),
        ModelFamily(name: "Llama", query: "llama", summary: "Meta's widely supported general-purpose models.",
                    tint: .cyan, capabilities: [.tools, .vision]),
        ModelFamily(name: "Mistral", query: "mistral", summary: "Fast European models for chat and code.",
                    tint: .orange, capabilities: [.tools]),
        ModelFamily(name: "DeepSeek", query: "deepseek", summary: "Step-by-step reasoning and coding.",
                    tint: .purple, capabilities: [.reasoning]),
        ModelFamily(name: "Phi", query: "phi", summary: "Microsoft's small models that punch above their size.",
                    tint: .pink, capabilities: [.reasoning, .compact]),
        ModelFamily(name: "Granite", query: "granite", summary: "IBM's models for documents and tools.",
                    tint: .gray, capabilities: [.tools, .compact]),
        ModelFamily(name: "SmolLM", query: "smollm", summary: "Tiny models for instant answers on any device.",
                    tint: .green, capabilities: [.compact]),
        ModelFamily(name: "Bonsai", query: "bonsai", summary: "Very low-bit models with a tiny memory footprint.",
                    tint: .brown, capabilities: [.compact])
    ]

    static func matching(repositoryID: String) -> ModelFamily? {
        let name = repositoryID.split(separator: "/").last.map { $0.lowercased() } ?? ""
        return featured.first { name.contains($0.query) }
    }
}
