import Foundation

/// A hand-picked MLX build suited to one class of device.
nonisolated struct RecommendedModel: Identifiable, Hashable, Sendable {
    let id: String
    let useCase: ModelSetupUseCase
    let approximateGigabytes: Double

    var name: String { id.split(separator: "/").last.map(String.init) ?? id }
}

/// iPhone and iPad get small builds that fit the per-app memory budget; Macs get larger ones.
// Chat, document and coding picks must be tagged "text-generation" on Hugging Face:
// the text search hides multimodal repositories.
nonisolated enum DeviceModelRecommendations {
    static func models(
        physicalMemoryBytes: UInt64 = ProcessInfo.processInfo.physicalMemory,
        platform: ModelExecutionPlatform = .current
    ) -> [RecommendedModel] {
        // Marketing memory sizes: a "8 GB" iPhone reports a little less.
        let gigabytes = (Double(physicalMemoryBytes) / 1_073_741_824).rounded()
        switch platform {
        case .iOS:
            if gigabytes < 8 {
                return [
                    model("Qwen3-0.6B-4bit", .quickChat, 0.4),
                    model("LFM2.5-1.2B-Instruct-4bit", .documents, 0.7),
                    model("Qwen2.5-Coder-1.5B-Instruct-4bit", .coding, 0.9),
                    model("SmolVLM2-500M-Video-Instruct-mlx", .vision, 1.0),
                ]
            }
            return [
                model("Llama-3.2-3B-Instruct-4bit", .quickChat, 1.8),
                model("Qwen3-4B-4bit", .documents, 2.3),
                model("Qwen2.5-Coder-1.5B-Instruct-4bit", .coding, 0.9),
                model("Qwen2.5-VL-3B-Instruct-4bit", .vision, 1.8),
            ]
        case .macOS:
            return [ModelSetupUseCase.quickChat, .documents, .coding, .vision].compactMap { useCase in
                macCandidates(for: useCase).first { fits($0, physicalMemoryBytes: physicalMemoryBytes) }
            }
        }
    }

    /// Largest first: a Mac gets the biggest build of each kind that fits its memory.
    /// The 44 GB and 60 GB builds are mixture-of-experts models for 96 GB Macs and up.
    private static func macCandidates(for useCase: ModelSetupUseCase) -> [RecommendedModel] {
        switch useCase {
        case .quickChat:
            [
                model("Qwen3-30B-A3B-4bit", useCase, 17),
                model("Qwen3-8B-4bit", useCase, 4.6),
                model("Llama-3.2-3B-Instruct-4bit", useCase, 1.8),
            ]
        case .documents:
            [
                model("GLM-4.5-Air-4bit", useCase, 60.1),
                model("Qwen3-Next-80B-A3B-Instruct-4bit", useCase, 44.8),
                model("Mistral-Small-3.2-24B-Instruct-2506-4bit", useCase, 14),
                model("Qwen3-14B-4bit", useCase, 7.9),
                model("Meta-Llama-3.1-8B-Instruct-4bit", useCase, 4.5),
                model("Qwen3-4B-4bit", useCase, 2.3),
            ]
        case .coding:
            [
                model("Qwen3-Coder-Next-4bit", useCase, 44.8),
                model("Qwen3-Coder-30B-A3B-Instruct-4bit", useCase, 17),
                model("Qwen2.5-Coder-7B-Instruct-4bit", useCase, 4.3),
                model("Qwen2.5-Coder-1.5B-Instruct-4bit", useCase, 0.9),
            ]
        case .vision:
            [
                model("gemma-3-27b-it-qat-4bit", useCase, 17),
                model("gemma-4-e4b-it-4bit", useCase, 5.2),
                model("gemma-4-e2b-it-4bit", useCase, 3.6),
                model("SmolVLM2-500M-Video-Instruct-mlx", useCase, 1.0),
            ]
        }
    }

    private static func fits(_ candidate: RecommendedModel, physicalMemoryBytes: UInt64) -> Bool {
        let fit = ModelCenterCatalogPolicy.memoryFit(
            weightBytes: ModelCenterCatalogPolicy.saturatingBytes(candidate.approximateGigabytes * 1_000_000_000),
            kvCacheBytesPerToken: nominalCacheBytesPerToken,
            physicalMemoryBytes: physicalMemoryBytes,
            platform: .macOS
        )
        return fit == .likelyFits || fit == .tight
    }

    /// A typical cache size, used until the repository's configuration is read.
    private static let nominalCacheBytesPerToken: Int64 = 100_000

    private static func model(_ name: String, _ useCase: ModelSetupUseCase, _ gigabytes: Double) -> RecommendedModel {
        RecommendedModel(id: "mlx-community/\(name)", useCase: useCase, approximateGigabytes: gigabytes)
    }
}
