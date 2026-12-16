import Foundation

nonisolated struct BenchmarkHistoryEntry: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let modelName: String
    let chipName: String
    let generationTokensPerSecond: Double?
    let prefillTokensPerSecond: Double?
    let timeToFirstToken: TimeInterval?
    let peakMemoryBytes: Int?
    let speculativeAcceptanceRate: Double?
    let completedAt: Date
    let performanceProfile: MLXPerformanceProfile?
    let loadDuration: TimeInterval?
    let totalDuration: TimeInterval?
    let promptTokenCount: Int?
    let generatedTokenCount: Int?
    let modelMemoryBytes: Int?
    let isWarmRun: Bool?
    let thermalState: String?
    let firstVisibleTokenTime: TimeInterval?
    let wallDecodeDuration: TimeInterval?
    let reasoningTokenCount: Int?
    let activeMemoryBytes: Int?
    let cacheMemoryBytes: Int?
    let isDebugBuild: Bool?
    let appVersion: String?

    init(
        id: UUID = UUID(),
        result: ModelBenchmarkResult,
        chipName: String = AppleSiliconHardwareProfile.current.chipName,
        appVersion: String? = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
    ) {
        self.id = id
        self.modelName = result.modelName
        self.chipName = chipName
        self.generationTokensPerSecond = result.generationTokensPerSecond
        self.prefillTokensPerSecond = result.prefillTokensPerSecond
        self.timeToFirstToken = result.timeToFirstToken
        self.peakMemoryBytes = result.peakMemoryBytes
        self.speculativeAcceptanceRate = result.speculativeAcceptanceRate
        self.completedAt = result.completedAt
        self.performanceProfile = result.performanceProfile
        self.loadDuration = result.loadDuration
        self.totalDuration = result.totalDuration
        self.promptTokenCount = result.promptTokenCount
        self.generatedTokenCount = result.generatedTokenCount
        self.modelMemoryBytes = result.modelMemoryBytes
        self.isWarmRun = result.isWarmRun
        self.thermalState = result.thermalStateLabel
        self.firstVisibleTokenTime = result.firstVisibleTokenTime
        self.wallDecodeDuration = result.wallDecodeDuration
        self.reasoningTokenCount = result.reasoningTokenCount
        self.activeMemoryBytes = result.activeMemoryBytes
        self.cacheMemoryBytes = result.cacheMemoryBytes
        self.isDebugBuild = result.isDebugBuild
        self.appVersion = appVersion
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.modelName = try container.decode(String.self, forKey: .modelName)
        self.chipName = try container.decode(String.self, forKey: .chipName)
        self.generationTokensPerSecond = try container.decodeIfPresent(Double.self, forKey: .generationTokensPerSecond)
        self.prefillTokensPerSecond = try container.decodeIfPresent(Double.self, forKey: .prefillTokensPerSecond)
        self.timeToFirstToken = try container.decodeIfPresent(TimeInterval.self, forKey: .timeToFirstToken)
        self.peakMemoryBytes = try container.decodeIfPresent(Int.self, forKey: .peakMemoryBytes)
        self.speculativeAcceptanceRate = try container.decodeIfPresent(Double.self, forKey: .speculativeAcceptanceRate)
        self.completedAt = try container.decode(Date.self, forKey: .completedAt)
        self.performanceProfile = try container.decodeIfPresent(MLXPerformanceProfile.self, forKey: .performanceProfile)
        self.loadDuration = try container.decodeIfPresent(TimeInterval.self, forKey: .loadDuration)
        self.totalDuration = try container.decodeIfPresent(TimeInterval.self, forKey: .totalDuration)
        self.promptTokenCount = try container.decodeIfPresent(Int.self, forKey: .promptTokenCount)
        self.generatedTokenCount = try container.decodeIfPresent(Int.self, forKey: .generatedTokenCount)
        self.modelMemoryBytes = try container.decodeIfPresent(Int.self, forKey: .modelMemoryBytes)
        self.isWarmRun = try container.decodeIfPresent(Bool.self, forKey: .isWarmRun)
        self.thermalState = try container.decodeIfPresent(String.self, forKey: .thermalState)
        self.firstVisibleTokenTime = try container.decodeIfPresent(TimeInterval.self, forKey: .firstVisibleTokenTime)
        self.wallDecodeDuration = try container.decodeIfPresent(TimeInterval.self, forKey: .wallDecodeDuration)
        self.reasoningTokenCount = try container.decodeIfPresent(Int.self, forKey: .reasoningTokenCount)
        self.activeMemoryBytes = try container.decodeIfPresent(Int.self, forKey: .activeMemoryBytes)
        self.cacheMemoryBytes = try container.decodeIfPresent(Int.self, forKey: .cacheMemoryBytes)
        self.isDebugBuild = try container.decodeIfPresent(Bool.self, forKey: .isDebugBuild)
        self.appVersion = try container.decodeIfPresent(String.self, forKey: .appVersion)
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case modelName
        case chipName
        case generationTokensPerSecond
        case prefillTokensPerSecond
        case timeToFirstToken
        case peakMemoryBytes
        case speculativeAcceptanceRate
        case completedAt
        case performanceProfile
        case loadDuration
        case totalDuration
        case promptTokenCount
        case generatedTokenCount
        case modelMemoryBytes
        case isWarmRun
        case thermalState
        case firstVisibleTokenTime
        case wallDecodeDuration
        case reasoningTokenCount
        case activeMemoryBytes
        case cacheMemoryBytes
        case isDebugBuild
        case appVersion
    }
}

actor BenchmarkHistoryStore {
    static let shared = BenchmarkHistoryStore()
    private static let maxEntries = 50

    private let fileManager: FileManager
    private let customFileURL: URL?

    init(fileManager: FileManager = .default, customFileURL: URL? = nil) {
        self.fileManager = fileManager
        self.customFileURL = customFileURL
    }

    func load() -> [BenchmarkHistoryEntry] {
        guard let url = try? resolveFileURL(),
              fileManager.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url)
        else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([BenchmarkHistoryEntry].self, from: data)) ?? []
    }

    @discardableResult
    func append(_ entry: BenchmarkHistoryEntry) throws -> [BenchmarkHistoryEntry] {
        var entries = load()
        entries.insert(entry, at: 0)
        if entries.count > Self.maxEntries {
            entries.removeLast(entries.count - Self.maxEntries)
        }
        try persist(entries)
        return entries
    }

    func clear() throws {
        try persist([])
    }

    nonisolated static func exportJSON(entries: [BenchmarkHistoryEntry]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(entries)
    }

    nonisolated static func exportCSV(entries: [BenchmarkHistoryEntry]) -> String {
        let header = "completed_at,app_version,build_config,model_name,chip_name,profile,thermal_state,is_warm_run,ttft_seconds,first_visible_seconds,prefill_tok_s,generation_tok_s,wall_decode_seconds,prompt_tokens,generated_tokens,reasoning_tokens,load_seconds,total_seconds,model_memory_bytes,active_memory_bytes,cache_memory_bytes,peak_memory_bytes,speculative_acceptance_rate"
        let formatter = ISO8601DateFormatter()
        var lines = [header]
        lines.reserveCapacity(entries.count + 1)

        for entry in entries {
            let fields: [String] = [
                csvField(formatter.string(from: entry.completedAt)),
                csvField(entry.appVersion ?? ""),
                csvField(entry.isDebugBuild.map { $0 ? "Debug" : "Release" } ?? ""),
                csvField(entry.modelName),
                csvField(entry.chipName),
                csvField(entry.performanceProfile?.rawValue ?? ""),
                csvField(entry.thermalState ?? ""),
                entry.isWarmRun.map { $0 ? "true" : "false" } ?? "",
                entry.timeToFirstToken.map { String(format: "%.4f", $0) } ?? "",
                entry.firstVisibleTokenTime.map { String(format: "%.4f", $0) } ?? "",
                entry.prefillTokensPerSecond.map { String(format: "%.2f", $0) } ?? "",
                entry.generationTokensPerSecond.map { String(format: "%.2f", $0) } ?? "",
                entry.wallDecodeDuration.map { String(format: "%.4f", $0) } ?? "",
                entry.promptTokenCount.map(String.init) ?? "",
                entry.generatedTokenCount.map(String.init) ?? "",
                entry.reasoningTokenCount.map(String.init) ?? "",
                entry.loadDuration.map { String(format: "%.3f", $0) } ?? "",
                entry.totalDuration.map { String(format: "%.3f", $0) } ?? "",
                entry.modelMemoryBytes.map(String.init) ?? "",
                entry.activeMemoryBytes.map(String.init) ?? "",
                entry.cacheMemoryBytes.map(String.init) ?? "",
                entry.peakMemoryBytes.map(String.init) ?? "",
                entry.speculativeAcceptanceRate.map { String(format: "%.4f", $0) } ?? "",
            ]
            lines.append(fields.joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    private nonisolated static func csvField(_ raw: String) -> String {
        if raw.contains(",") || raw.contains("\"") || raw.contains("\n") || raw.contains("\r") {
            let escaped = raw.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return raw
    }

    private func persist(_ entries: [BenchmarkHistoryEntry]) throws {
        let url = try resolveFileURL()
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(entries)
        try data.write(to: url, options: [.atomic])
    }

    private func resolveFileURL() throws -> URL {
        if let customFileURL { return customFileURL }
        let appSupport = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return appSupport
            .appendingPathComponent("Local MLX", isDirectory: true)
            .appendingPathComponent("benchmark-history.json")
    }
}
