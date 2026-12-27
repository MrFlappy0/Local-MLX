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
        // Marketing memory sizes: a "8 GB" device reports a little less.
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
            if gigabytes < 16 {
                return [
                    model("Llama-3.2-3B-Instruct-4bit", .quickChat, 1.8),
                    model("Qwen3-4B-4bit", .documents, 2.3),
                    model("Qwen2.5-Coder-1.5B-Instruct-4bit", .coding, 0.9),
                    model("gemma-4-e2b-it-4bit", .vision, 3.6),
                ]
            }
            if gigabytes < 32 {
                return [
                    model("Qwen3-8B-4bit", .quickChat, 4.6),
                    model("Qwen3-14B-4bit", .documents, 7.9),
                    model("Qwen2.5-Coder-7B-Instruct-4bit", .coding, 4.3),
                    model("gemma-4-e4b-it-4bit", .vision, 5.2),
                ]
            }
            return [
                model("Qwen3-30B-A3B-4bit", .quickChat, 17),
                model("Mistral-Small-3.2-24B-Instruct-2506-4bit", .documents, 14),
                model("Qwen3-Coder-30B-A3B-Instruct-4bit", .coding, 17),
                model("gemma-3-27b-it-qat-4bit", .vision, 17),
            ]
        }
    }

    private static func model(_ name: String, _ useCase: ModelSetupUseCase, _ gigabytes: Double) -> RecommendedModel {
        RecommendedModel(id: "mlx-community/\(name)", useCase: useCase, approximateGigabytes: gigabytes)
    }
}
