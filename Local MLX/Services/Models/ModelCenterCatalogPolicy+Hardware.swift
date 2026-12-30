import Foundation

nonisolated extension ModelCenterCatalogPolicy {
    /// Unified memory sizes Apple has sold in Macs, in gigabytes.
    private static let macMemoryTiers = [8, 16, 24, 32, 36, 48, 64, 96, 128, 192, 256, 512]

    /// The smallest Mac memory size on which the estimate stays within the working budget.
    /// Nil when the size is unknown or no listed Mac is large enough.
    static func minimumMacMemoryGigabytes(weightBytes: Int64?, kvCacheBytesPerToken: Int64? = nil) -> Int? {
        macMemoryTiers.first { gigabytes in
            let fit = memoryFit(
                weightBytes: weightBytes,
                kvCacheBytesPerToken: kvCacheBytesPerToken,
                physicalMemoryBytes: UInt64(gigabytes) << 30,
                platform: .macOS
            )
            return fit == .likelyFits || fit == .tight
        }
    }
}
