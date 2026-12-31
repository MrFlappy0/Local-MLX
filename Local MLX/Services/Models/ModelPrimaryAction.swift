import Foundation

/// The one thing a model's detail offers to do with it.
nonisolated enum ModelPrimaryAction: Equatable, Sendable {
    case use
    case installing
    case cancel
    case retry
    case download
    /// A download that stopped part way, with what is already on disk.
    case resume(bytes: Int64)

    static func resolve(
        isInstalled: Bool,
        isDownloading: Bool,
        isFinalizing: Bool,
        canRetry: Bool,
        cachedPartialBytes: Int64
    ) -> ModelPrimaryAction {
        if isInstalled { return .use }
        if isDownloading { return isFinalizing ? .installing : .cancel }
        if canRetry { return .retry }
        return cachedPartialBytes > 0 ? .resume(bytes: cachedPartialBytes) : .download
    }
}
