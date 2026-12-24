import Foundation

nonisolated struct ModelBenchmarkResult: Equatable, Sendable {
    let modelName: String
    let timeToFirstToken: TimeInterval?
    let firstVisibleTokenTime: TimeInterval?
    let prefillTokensPerSecond: Double?
    let generationTokensPerSecond: Double?
    let wallGenerationTokensPerSecond: Double?
    let promptTokenCount: Int
    let generatedTokenCount: Int
    let reasoningTokenCount: Int?
    let modelMemoryBytes: Int?
    let peakMemoryBytes: Int?
    let activeMemoryBytes: Int?
    let cacheMemoryBytes: Int?
    let speculativeAcceptanceRate: Double?
    let completedAt: Date
    let performanceProfile: MLXPerformanceProfile
    let loadDuration: TimeInterval?
    let decodeDuration: TimeInterval?
    let wallDecodeDuration: TimeInterval?
    let totalDuration: TimeInterval?
    let isWarmRun: Bool
    let isDebugBuild: Bool
    let thermalStateLabel: String

    init(
        modelName: String,
        timeToFirstToken: TimeInterval?,
        firstVisibleTokenTime: TimeInterval? = nil,
        prefillTokensPerSecond: Double?,
        generationTokensPerSecond: Double?,
        wallGenerationTokensPerSecond: Double? = nil,
        promptTokenCount: Int,
        generatedTokenCount: Int,
        reasoningTokenCount: Int? = nil,
        modelMemoryBytes: Int?,
        peakMemoryBytes: Int?,
        activeMemoryBytes: Int? = nil,
        cacheMemoryBytes: Int? = nil,
        speculativeAcceptanceRate: Double?,
        completedAt: Date,
        performanceProfile: MLXPerformanceProfile = .balanced,
        loadDuration: TimeInterval? = nil,
        decodeDuration: TimeInterval? = nil,
        wallDecodeDuration: TimeInterval? = nil,
        totalDuration: TimeInterval? = nil,
        isWarmRun: Bool = true,
        isDebugBuild: Bool = {
            #if DEBUG
            return true
            #else
            return false
            #endif
        }(),
        thermalStateLabel: String = "Nominal"
    ) {
        self.modelName = modelName
        self.timeToFirstToken = timeToFirstToken
        self.firstVisibleTokenTime = firstVisibleTokenTime
        self.prefillTokensPerSecond = prefillTokensPerSecond
        self.generationTokensPerSecond = generationTokensPerSecond
        self.wallGenerationTokensPerSecond = wallGenerationTokensPerSecond
        self.promptTokenCount = promptTokenCount
        self.generatedTokenCount = generatedTokenCount
        self.reasoningTokenCount = reasoningTokenCount
        self.modelMemoryBytes = modelMemoryBytes
        self.peakMemoryBytes = peakMemoryBytes
        self.activeMemoryBytes = activeMemoryBytes
        self.cacheMemoryBytes = cacheMemoryBytes
        self.speculativeAcceptanceRate = speculativeAcceptanceRate
        self.completedAt = completedAt
        self.performanceProfile = performanceProfile
        self.loadDuration = loadDuration
        self.decodeDuration = decodeDuration
        self.wallDecodeDuration = wallDecodeDuration
        self.totalDuration = totalDuration
        self.isWarmRun = isWarmRun
        self.isDebugBuild = isDebugBuild
        self.thermalStateLabel = thermalStateLabel
    }
}

nonisolated struct BenchmarkSuiteSummary: Equatable, Sendable {
    let runs: [ModelBenchmarkResult]
    let medianGenerationTPS: Double?
    let peakGenerationTPS: Double?
    let medianPrefillTPS: Double?
    let medianTTFT: TimeInterval?
    let peakMemoryBytes: Int?

    static func summarize(_ runs: [ModelBenchmarkResult]) -> BenchmarkSuiteSummary {
        let genRates = runs.compactMap(\.generationTokensPerSecond).filter { $0.isFinite && $0 > 0 }
        let prefillRates = runs.compactMap(\.prefillTokensPerSecond).filter { $0.isFinite && $0 > 0 }
        let ttfts = runs.compactMap(\.timeToFirstToken).filter { $0.isFinite && $0 >= 0 }
        let peaks = runs.compactMap(\.peakMemoryBytes).filter { $0 > 0 }
        return BenchmarkSuiteSummary(
            runs: runs,
            medianGenerationTPS: median(genRates),
            peakGenerationTPS: genRates.max(),
            medianPrefillTPS: median(prefillRates),
            medianTTFT: median(ttfts),
            peakMemoryBytes: peaks.max()
        )
    }

    private static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[mid - 1] + sorted[mid]) / 2.0
        }
        return sorted[mid]
    }
}
