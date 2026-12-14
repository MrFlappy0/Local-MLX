import Foundation

nonisolated struct ModelCatalogEntry: Identifiable, Hashable, Sendable {
    let id: String
    let kind: LocalModelKind
    let author: String?
    let revision: String
    let downloadFiles: [String]
    let estimatedSizeBytes: Int64?
    let estimatedWeightBytes: Int64?
    let parameterCount: Int64?
    let license: String?
    let cachedPartialBytes: Int64
    let maximumContextTokens: Int?
    let estimatedKVCacheBytesPerToken: Int64?
    let downloads: Int?
    let likes: Int?

    init(
        id: String,
        kind: LocalModelKind,
        author: String?,
        revision: String,
        downloadFiles: [String],
        estimatedSizeBytes: Int64?,
        estimatedWeightBytes: Int64?,
        parameterCount: Int64? = nil,
        license: String? = nil,
        cachedPartialBytes: Int64 = 0,
        maximumContextTokens: Int?,
        estimatedKVCacheBytesPerToken: Int64?,
        downloads: Int?,
        likes: Int?
    ) {
        self.id = id
        self.kind = kind
        self.author = author
        self.revision = revision
        self.downloadFiles = downloadFiles
        self.estimatedSizeBytes = estimatedSizeBytes
        self.estimatedWeightBytes = estimatedWeightBytes
        self.parameterCount = parameterCount
        self.license = license
        self.cachedPartialBytes = cachedPartialBytes
        self.maximumContextTokens = maximumContextTokens
        self.estimatedKVCacheBytesPerToken = estimatedKVCacheBytesPerToken
        self.downloads = downloads
        self.likes = likes
    }

    func withHydratedMetadata(
        estimatedSizeBytes: Int64?,
        estimatedWeightBytes: Int64?,
        parameterCount: Int64?,
        license: String? = nil,
        cachedPartialBytes: Int64? = nil
    ) -> ModelCatalogEntry {
        ModelCatalogEntry(
            id: id,
            kind: kind,
            author: author,
            revision: revision,
            downloadFiles: downloadFiles,
            estimatedSizeBytes: estimatedSizeBytes ?? self.estimatedSizeBytes,
            estimatedWeightBytes: estimatedWeightBytes ?? self.estimatedWeightBytes,
            parameterCount: parameterCount ?? self.parameterCount,
            license: license ?? self.license,
            cachedPartialBytes: cachedPartialBytes ?? self.cachedPartialBytes,
            maximumContextTokens: maximumContextTokens,
            estimatedKVCacheBytesPerToken: estimatedKVCacheBytesPerToken,
            downloads: downloads,
            likes: likes
        )
    }

    var title: String {
        id.split(separator: "/").last.map(String.init) ?? id
    }

    var hubURL: URL? {
        URL(string: "https://huggingface.co/\(id)")
    }
}

struct ModelCenterDownloadProgress: Sendable {
    let completedBytes: Int64
    let totalBytes: Int64
    /// Measured from real increases in the SDK's completed byte counter.
    /// This is a recent transfer rate, not a network-speed promise.
    let transferRateBytesPerSecond: Double?
    /// Time since the SDK last reported additional completed bytes.
    let secondsSinceLastByteUpdate: TimeInterval?
    /// Time since the current transfer (or a real SDK progress reset) began.
    let secondsSinceTransferStarted: TimeInterval

    init(
        completedBytes: Int64,
        totalBytes: Int64,
        transferRateBytesPerSecond: Double? = nil,
        secondsSinceLastByteUpdate: TimeInterval? = nil,
        secondsSinceTransferStarted: TimeInterval = 0
    ) {
        self.completedBytes = completedBytes
        self.totalBytes = totalBytes
        self.transferRateBytesPerSecond = transferRateBytesPerSecond
        self.secondsSinceLastByteUpdate = secondsSinceLastByteUpdate
        self.secondsSinceTransferStarted = secondsSinceTransferStarted
    }

    var fractionCompleted: Double? {
        guard totalBytes > 0 else { return nil }
        return min(max(Double(completedBytes) / Double(totalBytes), 0), 1)
    }

    var estimatedRemainingTime: TimeInterval? {
        guard let transferRateBytesPerSecond, transferRateBytesPerSecond > 0 else { return nil }
        return Double(max(totalBytes - completedBytes, 0)) / transferRateBytesPerSecond
    }
}


nonisolated struct ModelFileSize: Sendable {
    let name: String
    let sizeBytes: Int64?
}

nonisolated struct ModelFileSizeEstimate: Sendable {
    let totalBytes: Int64?
    let weightBytes: Int64?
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
        case .likelyFits: String(localized: "Likely fits")
        case .tight: String(localized: "Tight memory fit")
        case .mayExceed: String(localized: "May exceed memory")
        case .unknown: String(localized: "Memory fit unknown")
        }
    }
}

/// Uses the Hugging Face SDK already pulled in by mlx-swift-lm.
