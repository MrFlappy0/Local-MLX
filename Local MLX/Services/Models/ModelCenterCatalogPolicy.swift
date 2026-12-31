import Foundation
import HuggingFace

nonisolated enum ModelCenterCatalogPolicy {
    static let initialSearchLimit = 60
    private static let searchPageSize = 60
    private static let maximumSearchResults = 240

    private static let metadataFiles: Set<String> = [
        "config.json",
        "generation_config.json",
        "tokenizer.json",
        "tokenizer.model",
        "tokenizer_config.json",
        "special_tokens_map.json",
        "preprocessor_config.json",
        "processor_config.json",
        "image_processor_config.json",
        "video_preprocessor_config.json",
        "added_tokens.json",
        "vocab.json",
        "merges.txt",
        "chat_template.json",
        "chat_template.jinja",
        "spiece.model",
    ]

    private static let visionOrAudioMarkers = [
        "vision",
        "visual",
        "image-to-text",
        "image-text-to-text",
        "visual-question-answering",
        "video-text-to-text",
        "multimodal",
        "multi-modal",
        "audio",
        "speech",
    ]

    static func downloadFiles(from names: [String]) -> [String]? {
        let selected = Set(names.filter { name in
            guard isSafeRootFilename(name) else { return false }
            return metadataFiles.contains(name)
                || name.hasSuffix(".safetensors")
                || name.hasSuffix(".safetensors.index.json")
        })

        let hasConfiguration = selected.contains("config.json")
        let hasWeights = selected.contains(where: { $0.hasSuffix(".safetensors") })
        let hasTokenizer = selected.contains("tokenizer.json")
            || selected.contains("tokenizer.model")
            || (selected.contains("vocab.json") && selected.contains("merges.txt"))

        guard hasConfiguration, hasWeights, hasTokenizer else { return nil }
        return selected.sorted()
    }

    static func isPublicRepository(_ visibility: Repo.Visibility?) -> Bool {
        visibility?.isPublic == true
    }

    static func estimateSizes(from files: [ModelFileSize], selectedFiles: [String]) -> ModelFileSizeEstimate {
        let selected = Set(selectedFiles)
        var seenFiles = Set<String>()
        let includedFiles = files.filter { file in
            selected.contains(file.name) && seenFiles.insert(file.name).inserted
        }
        let weights = includedFiles.filter { $0.name.hasSuffix(".safetensors") }
        var fileSizes: [String: Int64] = [:]
        for file in includedFiles {
            if let sizeBytes = file.sizeBytes, sizeBytes >= 0 {
                fileSizes[file.name] = sizeBytes
            }
        }

        func exactTotal(_ values: [ModelFileSize]) -> Int64? {
            guard !values.isEmpty, values.allSatisfy({ ($0.sizeBytes ?? -1) >= 0 }) else {
                return nil
            }
            return values.reduce(Int64.zero) { saturatingSum($0, $1.sizeBytes ?? 0) }
        }

        return ModelFileSizeEstimate(
            totalBytes: exactTotal(includedFiles),
            weightBytes: exactTotal(weights),
            fileSizes: fileSizes
        )
    }

    /// Sizes come from repository files anyone can write: converting or adding them must not overflow.
    static func saturatingBytes(_ value: Double) -> Int64 {
        guard value > 0 else { return 0 }
        return value < Double(Int64.max) ? Int64(value) : .max
    }

    static func saturatingSum(_ lhs: Int64, _ rhs: Int64) -> Int64 {
        let (sum, overflows) = lhs.addingReportingOverflow(rhs)
        return overflows ? .max : sum
    }

    static let estimateContextTokens: Int64 = 4_096
    private static let runtimeOverheadBytes = 300_000_000.0

    /// With the model's cache size known: weights, a 4K-token context and the runtime.
    /// Otherwise a flat margin over the weights.
    static func estimatedRequiredRAMBytes(weightBytes: Int64?, kvCacheBytesPerToken: Int64? = nil) -> Int64? {
        guard let weightBytes, weightBytes > 0 else { return nil }
        guard let kvCacheBytesPerToken, kvCacheBytesPerToken > 0 else {
            return saturatingBytes(Double(weightBytes) * 1.5)
        }
        let cache = Double(kvCacheBytesPerToken) * Double(estimateContextTokens)
        return saturatingBytes(Double(weightBytes) * 1.15 + cache + runtimeOverheadBytes)
    }

    /// Repositories that ship weights but cannot hold a conversation.
    static func isAuxiliaryModel(repositoryID: String, tags: [String]) -> Bool {
        hasAnyToken(["embedding", "embeddings", "embed", "reranker", "rerank", "dflash", "eagle3"], in: [repositoryID] + tags)
    }

    /// The bits per weight declared in `quantization_config` or `quantization`.
    static func quantizationBits(from configuration: [String: Any]) -> Int? {
        for key in ["quantization_config", "quantization"] {
            if let block = configuration[key] as? [String: Any],
               let bits = (block["bits"] as? NSNumber)?.intValue,
               (1...16).contains(bits) {
                return bits
            }
        }
        return nil
    }

    static func nextSearchLimit(after currentLimit: Int) -> Int? {
        guard currentLimit >= initialSearchLimit,
              currentLimit < maximumSearchResults
        else { return nil }
        return min(currentLimit + searchPageSize, maximumSearchResults)
    }

    static func shouldOfferNextPage(hasMore: Bool, searchLimit: Int) -> Bool {
        hasMore && searchLimit < maximumSearchResults
    }

    static func downloadSortSize(estimatedSizeBytes: Int64?, estimatedWeightBytes: Int64?) -> Int64? {
        if let estimatedSizeBytes, estimatedSizeBytes > 0 {
            return estimatedSizeBytes
        }
        if let estimatedWeightBytes, estimatedWeightBytes > 0 {
            return estimatedWeightBytes
        }
        return nil
    }

    static func quantizationLabel(for modelID: String) -> String? {
        let lowercased = modelID.lowercased()
        if let bitMatch = lowercased.firstMatch(of: /(?:^|[^a-z0-9])(2|3|4|5|6|8)-?bit(?:$|[^a-z0-9])/) {
            return "\(bitMatch.1)-bit"
        }
        if containsToken("mxfp4", in: lowercased) { return "MXFP4" }
        if containsToken("bf16", in: lowercased) { return "BF16" }
        if containsToken("fp16", in: lowercased) { return "FP16" }
        if containsToken("fp8", in: lowercased) { return "FP8" }
        if containsToken("int8", in: lowercased) { return "INT8" }
        if containsToken("int4", in: lowercased) { return "INT4" }
        return nil
    }

    nonisolated enum ModelQuantizationCategory: String, CaseIterable, Identifiable, Sendable {
        case all
        case bit4
        case bit8
        case compact
        case float16

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all:
                return localizedString("All Quants")
            case .bit4:
                return localizedString("4-bit")
            case .bit8:
                return localizedString("8-bit")
            case .compact:
                return localizedString("Compact (2–3 / 5–6 bit)")
            case .float16:
                return localizedString("FP16 / BF16")
            }
        }

        func matches(repositoryID: String) -> Bool {
            matches(label: ModelCenterCatalogPolicy.quantizationLabel(for: repositoryID))
        }

        func matches(label: String?) -> Bool {
            switch self {
            case .all:
                return true
            case .bit4:
                return label == "4-bit" || label == "INT4" || label == "MXFP4"
            case .bit8:
                return label == "8-bit" || label == "INT8" || label == "FP8"
            case .compact:
                return label == "2-bit" || label == "3-bit" || label == "5-bit" || label == "6-bit"
            case .float16:
                return label == "FP16" || label == "BF16"
            }
        }
    }

    static func fileFormatSummary(for files: [String]) -> String {
        let trimmed = files
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !trimmed.isEmpty else {
            return localizedString("Pending file list")
        }

        let lowercased = trimmed.map { $0.lowercased() }
        let safetensorsCount = lowercased.filter { $0.hasSuffix(".safetensors") }.count
        let npzCount = lowercased.filter { $0.hasSuffix(".npz") }.count
        let ggufCount = lowercased.filter { $0.hasSuffix(".gguf") }.count
        let hasConfig = lowercased.contains { $0 == "config.json" || $0.hasSuffix("/config.json") }
        let hasTokenizer = lowercased.contains {
            $0.contains("tokenizer") || $0.hasSuffix(".tiktoken") || $0 == "vocab.json" || $0.hasSuffix("/vocab.json")
        }

        var parts: [String] = []
        if safetensorsCount > 1 {
            parts.append("Safetensors (\(safetensorsCount))")
        } else if safetensorsCount == 1 {
            parts.append("Safetensors")
        }
        if npzCount > 1 {
            parts.append("NPZ (\(npzCount))")
        } else if npzCount == 1 {
            parts.append("NPZ")
        }
        if ggufCount > 1 {
            parts.append("GGUF (\(ggufCount))")
        } else if ggufCount == 1 {
            parts.append("GGUF")
        }
        if hasConfig {
            parts.append(localizedString("Config"))
        }
        if hasTokenizer {
            parts.append(localizedString("Tokenizer"))
        }

        if parts.isEmpty {
            return localizedString("\(trimmed.count) repo files")
        }
        return parts.joined(separator: " · ")
    }

    static func isCodingModel(repositoryID: String, tags: [String]) -> Bool {
        hasAnyToken(
            ["coder", "coding", "code", "codestral", "starcoder", "devstral", "codeqwen", "codellama"],
            in: [repositoryID] + tags
        )
    }

    static func isReasoningModel(repositoryID: String, tags: [String]) -> Bool {
        hasAnyToken(["reasoning", "thinking", "qwq", "r1", "mathstral"], in: [repositoryID] + tags)
    }

    static func isLightweightModel(parameterCount: Int64?, weightBytes: Int64?) -> Bool {
        if let parameterCount, parameterCount > 0 {
            return parameterCount <= 4_000_000_000
        }
        guard let weightBytes, weightBytes > 0 else { return false }
        return weightBytes <= 2_500_000_000
    }

    private static func containsToken(_ token: String, in text: String) -> Bool {
        let escaped = NSRegularExpression.escapedPattern(for: token)
        guard let regex = try? Regex("(?:^|[^a-z0-9])\(escaped)(?:$|[^a-z0-9])") else {
            return text.contains(token)
        }
        return text.contains(regex)
    }

    static func formattedParameterCount(_ count: Int64) -> String {
        guard count > 0 else { return "—" }
        let billions = Double(count) / 1_000_000_000.0
        if billions >= 0.95 {
            let rounded = (billions * 10).rounded() / 10
            if abs(rounded.truncatingRemainder(dividingBy: 1)) < 0.05 || rounded >= 10 {
                return "\(Int(rounded.rounded()))B"
            }
            return String(format: "%.1fB", rounded)
        }
        let millions = max(1, Int((Double(count) / 1_000_000.0).rounded()))
        return "\(millions)M"
    }

    static func extractParameterCount(from safetensors: [String: Value]?) -> Int64? {
        guard let totalValue = safetensors?["total"] else { return nil }
        switch totalValue {
        case .int(let intVal):
            return intVal > 0 ? Int64(intVal) : nil
        case .double(let doubleVal):
            return doubleVal > 0 ? Int64(doubleVal) : nil
        case .string(let stringVal):
            if let parsed = Int64(stringVal), parsed > 0 { return parsed }
            return nil
        default:
            return nil
        }
    }

    /// Memory this app plans to give a model and its context, out of the device's physical memory.
    static func planningBudgetBytes(
        physicalMemoryBytes: UInt64,
        platform: ModelExecutionPlatform = .current
    ) -> Int64 {
        Int64(Double(physicalMemoryBytes) * platform.workingMemoryFraction)
    }

    static func memoryFit(
        weightBytes: Int64?,
        kvCacheBytesPerToken: Int64? = nil,
        physicalMemoryBytes: UInt64,
        platform: ModelExecutionPlatform = .current
    ) -> ModelMemoryFit {
        guard let estimate = estimatedRequiredRAMBytes(weightBytes: weightBytes, kvCacheBytesPerToken: kvCacheBytesPerToken),
              physicalMemoryBytes > 0 else { return .unknown }

        // Actual use changes with the model, context, and other apps.
        let estimatedWorkingSet = Double(estimate)
        let conservativeBudget = Double(planningBudgetBytes(physicalMemoryBytes: physicalMemoryBytes, platform: platform))
        if estimatedWorkingSet <= conservativeBudget * 0.70 { return .likelyFits }
        if estimatedWorkingSet <= conservativeBudget { return .tight }
        return .mayExceed
    }

    /// Returns the text-model configuration, preferring nested text settings where
    /// multimodal wrappers place their language-model dimensions.
    static func contextConfiguration(from configuration: [String: Any]) -> [String: Any] {
        guard let nestedTextConfiguration = configuration["text_config"] as? [String: Any] else {
            return configuration
        }
        return configuration.merging(nestedTextConfiguration) { _, nested in nested }
    }

    static func maximumContextTokens(from configuration: [String: Any]) -> Int? {
        integerValue(
            in: configuration,
            keys: ["max_position_embeddings", "max_seq_len", "max_sequence_length", "n_positions", "seq_length", "max_context_length"]
        )
    }

    /// Estimates the KV-cache cost per token using two-byte keys and values.
    /// Actual MLX cache formats and model implementations can differ.
    static func kvCacheBytesPerToken(from configuration: [String: Any]) -> Int64? {
        guard let layerCount = integerValue(
            in: configuration,
            keys: ["num_hidden_layers", "n_layer", "num_layers", "n_layers"]
        ),
        let keyValueHeads = integerValue(
            in: configuration,
            keys: ["num_key_value_heads", "n_head_kv", "num_kv_heads"]
        ) ?? integerValue(
            in: configuration,
            keys: ["num_attention_heads", "n_head", "attention_heads"]
        ),
        let headDimension = integerValue(in: configuration, keys: ["head_dim", "head_size"])
            ?? inferredHeadDimension(from: configuration),
        layerCount > 0,
        keyValueHeads > 0,
        headDimension > 0
        else {
            return nil
        }

        let bytes = Double(layerCount) * Double(keyValueHeads) * Double(headDimension) * 4
        guard bytes.isFinite, bytes > 0, bytes < Double(Int64.max) else { return nil }
        return Int64(bytes)
    }

    private static func inferredHeadDimension(from configuration: [String: Any]) -> Int? {
        guard let hiddenSize = integerValue(in: configuration, keys: ["hidden_size", "n_embd", "d_model", "dim"]),
              let attentionHeads = integerValue(in: configuration, keys: ["num_attention_heads", "n_head", "attention_heads"]),
              hiddenSize > 0,
              attentionHeads > 0,
              hiddenSize.isMultiple(of: attentionHeads)
        else {
            return nil
        }
        return hiddenSize / attentionHeads
    }

    private static func integerValue(in configuration: [String: Any], keys: [String]) -> Int? {
        for key in keys {
            guard let number = configuration[key] as? NSNumber else { continue }
            let value = number.intValue
            if value > 0 { return value }
        }
        return nil
    }

    static func isSafeRepositoryID(_ id: String) -> Bool {
        let components = id.split(separator: "/", omittingEmptySubsequences: false)
        guard components.count == 2 else { return false }
        return components.allSatisfy { component in
            guard !component.isEmpty, component != ".", component != ".." else { return false }
            return component.unicodeScalars.allSatisfy { scalar in
                CharacterSet.alphanumerics.contains(scalar)
                    || scalar == "-"
                    || scalar == "_"
                    || scalar == "."
            }
        }
    }

    static func hasVisionOrAudioTags(_ tags: [String]) -> Bool {
        tags.contains { tag in
            let normalized = tag.lowercased()
            return visionOrAudioMarkers.contains(where: normalized.contains)
        }
    }

    static func isAudioConfiguration(_ configuration: [String: Any]) -> Bool {
        ["audio_config", "audio_tower", "speech_config", "audio_token_id"]
            .contains(where: { configuration[$0] != nil })
    }

    static func kind(from configuration: [String: Any]) -> LocalModelKind {
        let visionKeys = [
            "vision_config", "vision_tower", "visual", "mm_vision_tower",
            "vision_token_index", "image_token_index", "image_token_id",
            "video_token_index", "video_token_id", "cross_attention_layers",
        ]
        if visionKeys.contains(where: { configuration[$0] != nil }) {
            return .vision
        }

        let modelType = (configuration["model_type"] as? String ?? "").lowercased()
        let architectures = (configuration["architectures"] as? [String] ?? []).map { $0.lowercased() }
        let explicitVisionMarkers = ["llava", "mllama", "vision", "image", "vlm", "_vl", "-vl"]
        let isVision = ([modelType] + architectures).contains { identifier in
            if explicitVisionMarkers.contains(where: identifier.contains) {
                return true
            }
            if (identifier.contains("gemma3") || identifier.contains("gemma4")),
               !identifier.contains("text"),
               !identifier.contains("causallm") {
                return true
            }
            return false
        }
        return isVision ? .vision : .text
    }

    static func estimatedContextTokens(
        for model: ModelCatalogEntry,
        physicalMemoryBytes: UInt64 = ProcessInfo.processInfo.physicalMemory,
        platform: ModelExecutionPlatform = .current
    ) -> Int? {
        ModelSetupAdvisor.estimatedUsableContextTokens(
            maximumContextTokens: model.maximumContextTokens,
            weightBytes: model.estimatedWeightBytes,
            kvCacheBytesPerToken: model.estimatedKVCacheBytesPerToken,
            physicalMemoryBytes: physicalMemoryBytes,
            platform: platform
        )
    }

    static func license(fromCardData cardData: [String: Value]?, tags: [String]?) -> String? {
        if let rawLicense = cardData?["license"] {
            switch rawLicense {
            case .string(let value):
                if let formatted = formattedLicense(from: value) {
                    return formatted
                }
            case .array(let values):
                for item in values {
                    if case .string(let value) = item, let formatted = formattedLicense(from: value) {
                        return formatted
                    }
                }
            default:
                break
            }
        }
        for tag in tags ?? [] where tag.lowercased().hasPrefix("license:") {
            let raw = String(tag.dropFirst("license:".count))
            if let formatted = formattedLicense(from: raw) {
                return formatted
            }
        }
        return nil
    }

    static func metadataStrings(fromCardData cardData: [String: Value]?, key: String) -> [String] {
        guard let value = cardData?[key] else { return [] }
        let candidates: [String]
        switch value {
        case .string(let string):
            candidates = [string]
        case .array(let values):
            candidates = values.compactMap { item in
                if case .string(let string) = item { return string }
                return nil
            }
        default:
            candidates = []
        }
        return normalizedMetadataValues(candidates)
    }

    static func languages(fromCardData cardData: [String: Value]?, tags: [String]?) -> [String] {
        let taggedLanguages = (tags ?? []).compactMap { tag -> String? in
            guard tag.lowercased().hasPrefix("language:") else { return nil }
            return String(tag.dropFirst("language:".count))
        }
        return normalizedMetadataValues(metadataStrings(fromCardData: cardData, key: "language") + taggedLanguages)
    }

    static func baseModels(fromCardData cardData: [String: Value]?, tags: [String]?) -> [String] {
        let taggedModels = (tags ?? []).compactMap { tag -> String? in
            guard tag.lowercased().hasPrefix("base_model:") else { return nil }
            return String(tag.dropFirst("base_model:".count))
        }
        return normalizedMetadataValues(metadataStrings(fromCardData: cardData, key: "base_model") + taggedModels)
    }

    static func catalogTags(from tags: [String]?) -> [String] {
        let genericTags: Set<String> = ["mlx", "safetensors", "transformers", "pytorch"]
        return normalizedMetadataValues((tags ?? []).filter { tag in
            let normalized = tag.lowercased()
            return !genericTags.contains(normalized)
                && !normalized.hasPrefix("language:")
                && !normalized.hasPrefix("base_model:")
                && !normalized.hasPrefix("license:")
        })
    }

    static func safeMetadataLabel(_ value: String?) -> String? {
        guard let value else { return nil }
        return normalizedMetadataValues([value]).first
    }

    static func formattedLicense(from raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        switch trimmed.lowercased() {
        case "apache-2.0", "apache2.0", "apache2": return "Apache 2.0"
        case "mit": return "MIT"
        case "bsd-3-clause": return "BSD-3"
        case "bsd-2-clause": return "BSD-2"
        case "gemma": return "Gemma"
        case "llama3", "llama3.1", "llama3.2", "llama3.3", "llama4":
            return trimmed.replacingOccurrences(of: "llama", with: "Llama ", options: .caseInsensitive)
        case "cc-by-4.0": return "CC-BY 4.0"
        case "cc-by-nc-4.0": return "CC-BY-NC 4.0"
        case "other": return nil
        default:
            return trimmed.count <= 24 ? trimmed.uppercased() : String(trimmed.prefix(24))
        }
    }

    private static func isSafeRootFilename(_ name: String) -> Bool {
        guard !name.isEmpty,
              !name.hasPrefix("."),
              !name.contains("/"),
              !name.contains("\\"),
              !name.contains("..")
        else {
            return false
        }

        return name.unicodeScalars.allSatisfy { scalar in
            CharacterSet.alphanumerics.contains(scalar)
                || scalar == "-"
                || scalar == "_"
                || scalar == "."
        }
    }

    private static func hasAnyToken(_ terms: [String], in values: [String]) -> Bool {
        values.contains { value in
            terms.contains { containsToken($0, in: value.lowercased()) }
        }
    }

    private static func normalizedMetadataValues(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.compactMap { value in
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  trimmed.count <= 64,
                  !trimmed.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
                  seen.insert(trimmed.lowercased()).inserted
            else {
                return nil
            }
            return trimmed
        }
        .prefix(12)
        .map { $0 }
    }
}
