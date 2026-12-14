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

    init(
        id: UUID = UUID(),
        result: ModelBenchmarkResult,
        chipName: String = AppleSiliconHardwareProfile.current.chipName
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
