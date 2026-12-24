import Foundation
import Network

/// A reason to ask before starting a model download.
nonisolated enum ModelDownloadWarning: Hashable, Sendable {
    case insufficientSpace(requiredBytes: Int64, availableBytes: Int64)
    case expensiveNetwork

    var message: String {
        switch self {
        case .insufficientSpace(let requiredBytes, let availableBytes):
            let required = requiredBytes.formatted(.byteCount(style: .file))
            let available = availableBytes.formatted(.byteCount(style: .file))
            return localizedString("This download needs about \(required), but only \(available) is free.")
        case .expensiveNetwork:
            return localizedString("You're on a cellular or other metered network. This download may use your data plan.")
        }
    }
}

nonisolated struct ModelDownloadConfirmation: Sendable {
    let model: ModelCatalogEntry
    let warnings: [ModelDownloadWarning]
}

/// Checks free space and network cost. Nothing leaves the device.
nonisolated enum ModelDownloadPreflight {
    /// Room left over for temporary files and the system.
    static let spaceMarginBytes: Int64 = 500_000_000

    /// Unknown sizes or capacities never raise a warning.
    static func warnings(
        estimatedSizeBytes: Int64?,
        cachedPartialBytes: Int64,
        availableBytes: Int64?,
        isNetworkExpensive: Bool
    ) -> [ModelDownloadWarning] {
        var warnings: [ModelDownloadWarning] = []
        if let size = estimatedSizeBytes, size > 0, let availableBytes {
            let required = max(0, size - cachedPartialBytes) + spaceMarginBytes
            if required > availableBytes {
                warnings.append(.insufficientSpace(requiredBytes: required, availableBytes: availableBytes))
            }
        }
        if isNetworkExpensive {
            warnings.append(.expensiveNetwork)
        }
        return warnings
    }

    static func warnings(for model: ModelCatalogEntry) async -> [ModelDownloadWarning] {
        warnings(
            estimatedSizeBytes: model.estimatedSizeBytes,
            cachedPartialBytes: model.cachedPartialBytes,
            availableBytes: availableCapacityBytes(),
            isNetworkExpensive: await isNetworkExpensive()
        )
    }

    /// Declared in PrivacyInfo.xcprivacy under the disk space category (E174.1).
    private static func availableCapacityBytes() -> Int64? {
        let values = try? URL.homeDirectory.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey,
        ])
        // Some volumes report zero for important usage; fall back to the plain figure.
        if let important = values?.volumeAvailableCapacityForImportantUsage, important > 0 {
            return important
        }
        return values?.volumeAvailableCapacity.map(Int64.init)
    }

    private static func isNetworkExpensive() async -> Bool {
        for await path in NWPathMonitor() {
            return path.isExpensive
        }
        return false
    }
}
