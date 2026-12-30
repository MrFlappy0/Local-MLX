import Foundation

nonisolated struct ModelCatalogEntry: Identifiable, Hashable, Sendable {
    let id: String
    let kind: LocalModelKind
    let author: String?
    let revision: String
    let downloadFiles: [String]
    let selectedFileSizes: [String: Int64]
    let estimatedSizeBytes: Int64?
    let estimatedWeightBytes: Int64?
    let parameterCount: Int64?
    let license: String?
    let cachedPartialBytes: Int64
    let maximumContextTokens: Int?
    let estimatedKVCacheBytesPerToken: Int64?
    let downloads: Int?
    let likes: Int?
    let pipelineTag: String?
    let architecture: String?
    let languages: [String]
    let baseModels: [String]
    let tags: [String]
    let lastModified: Date?
    /// Bits per weight declared by the repository's configuration, when it is quantized.
    let quantizationBits: Int?
    /// False for base models, which answer poorly in a chat.
    let hasChatTemplate: Bool
    let mixtureOfExperts: MixtureOfExperts?

    init(
        id: String,
        kind: LocalModelKind,
        author: String?,
        revision: String,
        downloadFiles: [String],
        selectedFileSizes: [String: Int64] = [:],
        estimatedSizeBytes: Int64?,
        estimatedWeightBytes: Int64?,
        parameterCount: Int64? = nil,
        license: String? = nil,
        cachedPartialBytes: Int64 = 0,
        maximumContextTokens: Int?,
        estimatedKVCacheBytesPerToken: Int64?,
        downloads: Int?,
        likes: Int?,
        pipelineTag: String? = nil,
        architecture: String? = nil,
        languages: [String] = [],
        baseModels: [String] = [],
        tags: [String] = [],
        lastModified: Date? = nil,
        quantizationBits: Int? = nil,
        hasChatTemplate: Bool = true,
        mixtureOfExperts: MixtureOfExperts? = nil
    ) {
        self.id = id
        self.kind = kind
        self.author = author
        self.revision = revision
        self.downloadFiles = downloadFiles
        self.selectedFileSizes = selectedFileSizes
        self.estimatedSizeBytes = estimatedSizeBytes
        self.estimatedWeightBytes = estimatedWeightBytes
        self.parameterCount = parameterCount
        self.license = license
        self.cachedPartialBytes = cachedPartialBytes
        self.maximumContextTokens = maximumContextTokens
        self.estimatedKVCacheBytesPerToken = estimatedKVCacheBytesPerToken
        self.downloads = downloads
        self.likes = likes
        self.pipelineTag = pipelineTag
        self.architecture = architecture
        self.languages = languages
        self.baseModels = baseModels
        self.tags = tags
        self.lastModified = lastModified
        self.quantizationBits = quantizationBits
        self.hasChatTemplate = hasChatTemplate
        self.mixtureOfExperts = mixtureOfExperts
    }

    func withHydratedMetadata(
        estimatedSizeBytes: Int64?,
        estimatedWeightBytes: Int64?,
        parameterCount: Int64?,
        license: String? = nil,
        cachedPartialBytes: Int64? = nil,
        selectedFileSizes: [String: Int64]? = nil,
        maximumContextTokens: Int? = nil,
        estimatedKVCacheBytesPerToken: Int64? = nil,
        mixtureOfExperts: MixtureOfExperts? = nil
    ) -> ModelCatalogEntry {
        ModelCatalogEntry(
            id: id,
            kind: kind,
            author: author,
            revision: revision,
            downloadFiles: downloadFiles,
            selectedFileSizes: selectedFileSizes ?? self.selectedFileSizes,
            estimatedSizeBytes: estimatedSizeBytes ?? self.estimatedSizeBytes,
            estimatedWeightBytes: estimatedWeightBytes ?? self.estimatedWeightBytes,
            parameterCount: parameterCount ?? self.parameterCount,
            license: license ?? self.license,
            cachedPartialBytes: cachedPartialBytes ?? self.cachedPartialBytes,
            maximumContextTokens: maximumContextTokens ?? self.maximumContextTokens,
            estimatedKVCacheBytesPerToken: estimatedKVCacheBytesPerToken ?? self.estimatedKVCacheBytesPerToken,
            downloads: downloads,
            likes: likes,
            pipelineTag: pipelineTag,
            architecture: architecture,
            languages: languages,
            baseModels: baseModels,
            tags: tags,
            lastModified: lastModified,
            quantizationBits: quantizationBits,
            hasChatTemplate: hasChatTemplate,
            mixtureOfExperts: mixtureOfExperts ?? self.mixtureOfExperts
        )
    }

    /// The declared precision when known, otherwise what the repository name says.
    var quantizationLabel: String? {
        quantizationBits.map { "\($0)-bit" } ?? ModelCenterCatalogPolicy.quantizationLabel(for: id)
    }

    var title: String {
        id.split(separator: "/").last.map(String.init) ?? id
    }

    var hubURL: URL? {
        URL(string: "https://huggingface.co/\(id)")
    }
}

nonisolated enum ModelDownloadStage: String, Equatable, Sendable {
    case queued
    case preparing
    case resolvingFiles
    case downloading
    case verifying
    case finalizing
    case completed
    case cancelled
    case failed

    var displayTitle: String {
        switch self {
        case .queued: localizedString("Queued")
        case .preparing: localizedString("Preparing download…")
        case .resolvingFiles: localizedString("Resolving model files…")
        case .downloading: localizedString("Downloading model weights…")
        case .verifying: localizedString("Verifying integrity…")
        case .finalizing: localizedString("Installing model…")
        case .completed: localizedString("Ready")
        case .cancelled: localizedString("Download cancelled")
        case .failed: localizedString("Download failed")
        }
    }

    var isTerminal: Bool {
        switch self {
        case .completed, .cancelled, .failed: true
        default: false
        }
    }
}

nonisolated struct ModelCenterDownloadProgress: Sendable {
    let stage: ModelDownloadStage
    let completedBytes: Int64
    let totalBytes: Int64
    /// Measured from real increases in the SDK's completed byte counter.
    /// This is a recent transfer rate, not a network-speed promise.
    let transferRateBytesPerSecond: Double?
    /// Time since the SDK last reported additional completed bytes.
    let secondsSinceLastByteUpdate: TimeInterval?
    /// Time since the current transfer (or a real SDK progress reset) began.
    let secondsSinceTransferStarted: TimeInterval
    let currentFileName: String?
    let completedFiles: Int?
    let totalFiles: Int?
    let isIndeterminate: Bool

    init(
        completedBytes: Int64,
        totalBytes: Int64,
        transferRateBytesPerSecond: Double? = nil,
        secondsSinceLastByteUpdate: TimeInterval? = nil,
        secondsSinceTransferStarted: TimeInterval = 0,
        stage: ModelDownloadStage = .downloading,
        currentFileName: String? = nil,
        completedFiles: Int? = nil,
        totalFiles: Int? = nil,
        isIndeterminate: Bool = false
    ) {
        self.stage = stage
        self.completedBytes = completedBytes
        self.totalBytes = totalBytes
        self.transferRateBytesPerSecond = transferRateBytesPerSecond
        self.secondsSinceLastByteUpdate = secondsSinceLastByteUpdate
        self.secondsSinceTransferStarted = secondsSinceTransferStarted
        self.currentFileName = currentFileName
        self.completedFiles = completedFiles
        self.totalFiles = totalFiles
        self.isIndeterminate = isIndeterminate
    }

    var fractionCompleted: Double? {
        guard !isIndeterminate, totalBytes > 0 else { return nil }
        return min(max(Double(completedBytes) / Double(totalBytes), 0), 1)
    }

    var displayFraction: Double? {
        switch stage {
        case .completed:
            return 1.0
        case .queued, .preparing, .resolvingFiles, .verifying, .finalizing, .cancelled, .failed:
            return nil
        case .downloading:
            return fractionCompleted
        }
    }

    var estimatedRemainingTime: TimeInterval? {
        guard !isIndeterminate,
              totalBytes > 0,
              let transferRateBytesPerSecond,
              transferRateBytesPerSecond > 0
        else { return nil }
        let remainingBytes = max(totalBytes - completedBytes, 0)
        guard remainingBytes > 0 else { return 0 }
        let eta = Double(remainingBytes) / transferRateBytesPerSecond
        guard eta.isFinite, eta <= 172_800 else { return nil }
        return eta
    }

    var isCalculatingSpeed: Bool {
        guard stage == .downloading,
              !isIndeterminate,
              transferRateBytesPerSecond == nil,
              completedBytes > 0,
              completedBytes < totalBytes || totalBytes == 0
        else { return false }
        let idle = secondsSinceLastByteUpdate ?? secondsSinceTransferStarted
        return idle < 15
    }

    var isWaitingForData: Bool {
        guard stage == .downloading else { return false }
        let idle = secondsSinceLastByteUpdate ?? secondsSinceTransferStarted
        return idle >= 15
    }

    func formattedPercentage(locale: Locale = AppLanguage.locale) -> String? {
        guard let fraction = displayFraction else { return nil }
        let clamped = min(max(fraction, 0), 1)
        if clamped == 0 {
            if completedBytes > 0, totalBytes > 0 {
                let minText = (0.1).formatted(.number.precision(.fractionLength(1)).locale(locale))
                return "\(minText)%"
            }
            return "0%"
        }
        let rawPercent = clamped * 100
        if rawPercent < 10 {
            let adjusted = max(rawPercent, completedBytes > 0 ? 0.1 : 0.0)
            let formatted = adjusted.formatted(.number.precision(.fractionLength(1)).locale(locale))
            return "\(formatted)%"
        }
        let rounded = Int(rawPercent.rounded())
        let formatted = rounded.formatted(.number.locale(locale))
        return "\(formatted)%"
    }

    func formattedByteProgress(locale: Locale = AppLanguage.locale) -> String? {
        if totalBytes > 0 {
            let done = completedBytes.formatted(.byteCount(style: .file).locale(locale))
            let total = totalBytes.formatted(.byteCount(style: .file).locale(locale))
            return "\(done) / \(total)"
        }
        if let completedFiles, let totalFiles, totalFiles > 0 {
            return localizedString("File \(completedFiles) of \(totalFiles)", locale: locale)
        }
        if completedBytes > 0 {
            let done = completedBytes.formatted(.byteCount(style: .file).locale(locale))
            return localizedString("\(done) downloaded", locale: locale)
        }
        return nil
    }

    func formattedSpeed(locale: Locale = AppLanguage.locale) -> String? {
        guard let transferRateBytesPerSecond,
              transferRateBytesPerSecond.isFinite,
              transferRateBytesPerSecond >= 1
        else { return nil }
        let rateText = Int64(transferRateBytesPerSecond.rounded()).formatted(.byteCount(style: .file).locale(locale))
        return "\(rateText)/s"
    }

    func formattedETA(locale: Locale = AppLanguage.locale) -> String? {
        guard let remaining = estimatedRemainingTime, remaining > 0 else { return nil }
        if remaining < 60 {
            let seconds = max(Int(remaining.rounded(.up)), 1)
            return localizedString("\(seconds)s remaining", locale: locale)
        }
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = remaining >= 3_600 ? [.hour, .minute] : [.minute, .second]
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 2
        var calendar = Calendar.current
        calendar.locale = locale
        formatter.calendar = calendar
        guard let formatted = formatter.string(from: remaining) else { return nil }
        return localizedString("\(formatted) remaining", locale: locale)
    }
}

/// Deterministic download progress state machine and weighted byte-rate tracker.
nonisolated struct ModelDownloadProgressTracker: Sendable {
    private struct Sample: Sendable {
        let date: Date
        let completedBytes: Int64
    }

    private let expectedTotalBytes: Int64?
    private let totalFiles: Int
    private var samples: [Sample] = []
    private var highWaterCompletedBytes: Int64 = 0
    private var lastObservedTotalBytes: Int64 = 0
    private var lastByteUpdateDate: Date?
    private var smoothedRateBytesPerSecond: Double?
    private var transferStartedAt: Date

    private static let allowedFileExtensions: Set<String> = [
        "safetensors", "json", "model", "tiktoken", "txt", "bin", "gguf", "mlx", "vocab", "merges"
    ]

    /// Rejects Foundation/URLSession raw byte counter strings (e.g. "Downloading 15947370 of 4623782544")
    /// and returns only genuine model artifact filenames.
    static func sanitizeCurrentFileName(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty
        else { return nil }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("downloading ") || lower.contains(" of ") && trimmed.rangeOfCharacter(from: .decimalDigits) != nil {
            // Only reject "X of Y" when it is a raw byte progress string rather than a sharded safetensors filename.
            if !trimmed.contains(".") {
                return nil
            }
        }
        let candidate = (trimmed as NSString).lastPathComponent
        let ext = (candidate as NSString).pathExtension.lowercased()
        guard allowedFileExtensions.contains(ext) else { return nil }
        return candidate
    }

    init(
        expectedTotalBytes: Int64? = nil,
        totalFiles: Int = 0,
        now: Date = .now
    ) {
        self.expectedTotalBytes = (expectedTotalBytes ?? 0) > 0 ? expectedTotalBytes : nil
        self.totalFiles = max(totalFiles, 0)
        self.lastObservedTotalBytes = (expectedTotalBytes ?? 0) > 0 ? (expectedTotalBytes ?? 0) : 0
        self.transferStartedAt = now
    }

    mutating func update(
        completedUnitCount: Int64,
        totalUnitCount: Int64,
        sdkFractionCompleted: Double?,
        currentFileName: String? = nil,
        now: Date = .now
    ) -> ModelCenterDownloadProgress {
        let rawCompleted = max(completedUnitCount, 0)
        let rawTotal = max(totalUnitCount, 0)
        let isLikelyByteCount = rawTotal > 100_000
        let isFileCountMode = rawTotal > 0
            && !isLikelyByteCount
            && rawTotal <= max(Int64(totalFiles) * 2, 64)
            && rawCompleted <= rawTotal

        let previousBytes = highWaterCompletedBytes
        var resolvedCompletedFiles: Int?
        var resolvedTotalFiles: Int? = totalFiles > 0 ? totalFiles : nil
        var resolvedTotalBytes: Int64
        var isIndeterminate = false

        if isFileCountMode {
            resolvedCompletedFiles = Int(min(rawCompleted, rawTotal))
            resolvedTotalFiles = Int(rawTotal)
            resolvedTotalBytes = expectedTotalBytes ?? 0

            if let expected = expectedTotalBytes,
               expected > 0,
               let frac = sdkFractionCompleted,
               frac.isFinite,
               (0...1).contains(frac) {
                let weightedBytes = min(Int64((Double(expected) * frac).rounded()), expected)
                if weightedBytes > 0 {
                    highWaterCompletedBytes = max(highWaterCompletedBytes, weightedBytes)
                }
            } else {
                isIndeterminate = true
            }
        } else {
            if rawCompleted == 0 && highWaterCompletedBytes > 0 && rawTotal == 0 {
                samples.removeAll(keepingCapacity: true)
                lastByteUpdateDate = nil
                transferStartedAt = now
                highWaterCompletedBytes = 0
            } else {
                highWaterCompletedBytes = max(highWaterCompletedBytes, rawCompleted)
            }
            let baseTotal = max(rawTotal, expectedTotalBytes ?? 0)
            resolvedTotalBytes = baseTotal > 0 ? max(baseTotal, highWaterCompletedBytes) : 0
            if resolvedTotalBytes <= 0 {
                isIndeterminate = true
            }
        }

        if resolvedTotalBytes > 0 {
            lastObservedTotalBytes = max(lastObservedTotalBytes, resolvedTotalBytes)
        }

        if highWaterCompletedBytes > previousBytes {
            samples.append(Sample(date: now, completedBytes: highWaterCompletedBytes))
            lastByteUpdateDate = now
            let windowStart = now.addingTimeInterval(-10)
            while samples.count > 1, samples[1].date < windowStart {
                samples.removeFirst()
            }
            if let first = samples.first,
               let last = samples.last,
               first.date < last.date {
                let elapsed = last.date.timeIntervalSince(first.date)
                let transferred = last.completedBytes - first.completedBytes
                if elapsed >= 0.35, transferred > 0 {
                    let instantaneous = Double(transferred) / elapsed
                    if let previousEMA = smoothedRateBytesPerSecond {
                        smoothedRateBytesPerSecond = previousEMA * 0.65 + instantaneous * 0.35
                    } else {
                        smoothedRateBytesPerSecond = instantaneous
                    }
                }
            }
        } else if rawCompleted == 0 && highWaterCompletedBytes == 0 {
            smoothedRateBytesPerSecond = nil
        }

        let transferRate: Double?
        if let smoothed = smoothedRateBytesPerSecond,
           let lastByteUpdateDate,
           now.timeIntervalSince(lastByteUpdateDate) <= 8 {
            transferRate = smoothed
        } else {
            transferRate = nil
        }

        let secondsSinceLastByte = lastByteUpdateDate.map { max(now.timeIntervalSince($0), 0) }
        let cleanFileName = Self.sanitizeCurrentFileName(currentFileName)

        return ModelCenterDownloadProgress(
            completedBytes: highWaterCompletedBytes,
            totalBytes: resolvedTotalBytes,
            transferRateBytesPerSecond: transferRate,
            secondsSinceLastByteUpdate: secondsSinceLastByte,
            secondsSinceTransferStarted: max(now.timeIntervalSince(transferStartedAt), 0),
            stage: .downloading,
            currentFileName: cleanFileName,
            completedFiles: resolvedCompletedFiles,
            totalFiles: resolvedTotalFiles,
            isIndeterminate: isIndeterminate
        )
    }

    func transition(
        to stage: ModelDownloadStage,
        currentFileName: String? = nil,
        now: Date = .now
    ) -> ModelCenterDownloadProgress {
        let total = max(lastObservedTotalBytes, expectedTotalBytes ?? 0)
        let completed = stage == .completed && total > 0 ? total : highWaterCompletedBytes
        return ModelCenterDownloadProgress(
            completedBytes: completed,
            totalBytes: total,
            transferRateBytesPerSecond: nil,
            secondsSinceLastByteUpdate: lastByteUpdateDate.map { max(now.timeIntervalSince($0), 0) },
            secondsSinceTransferStarted: max(now.timeIntervalSince(transferStartedAt), 0),
            stage: stage,
            currentFileName: Self.sanitizeCurrentFileName(currentFileName),
            completedFiles: stage == .completed && totalFiles > 0 ? totalFiles : nil,
            totalFiles: totalFiles > 0 ? totalFiles : nil,
            isIndeterminate: stage == .queued || stage == .preparing || stage == .resolvingFiles || total <= 0
        )
    }
}


nonisolated struct ModelFileSize: Sendable {
    let name: String
    let sizeBytes: Int64?
}

nonisolated struct ModelFileSizeEstimate: Sendable {
    let totalBytes: Int64?
    let weightBytes: Int64?
    let fileSizes: [String: Int64]
}

nonisolated enum ModelMemoryFit: Hashable, Sendable {
    case likelyFits
    case tight
    case mayExceed
    case unknown

    var titleKey: String {
        switch self {
        case .likelyFits: "Likely fits"
        case .tight: "Tight memory fit"
        case .mayExceed: "May exceed memory"
        case .unknown: "Memory fit unknown"
        }
    }

    var title: String {
        switch self {
        case .likelyFits: localizedString("Likely fits")
        case .tight: localizedString("Tight memory fit")
        case .mayExceed: localizedString("May exceed memory")
        case .unknown: localizedString("Memory fit unknown")
        }
    }
}

/// Uses the Hugging Face SDK already pulled in by mlx-swift-lm.
