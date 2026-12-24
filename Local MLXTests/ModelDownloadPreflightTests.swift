import Testing
@testable import Local_MLX

@Suite("Model download preflight")
struct ModelDownloadPreflightTests {
    private let margin = ModelDownloadPreflight.spaceMarginBytes

    @Test("a download that fits on an inexpensive network needs no confirmation")
    func fits() {
        #expect(ModelDownloadPreflight.warnings(
            estimatedSizeBytes: 1_000, cachedPartialBytes: 0,
            availableBytes: 1_000 + margin, isNetworkExpensive: false
        ).isEmpty)
    }

    @Test("missing space and a metered network are both reported")
    func warnsTwice() {
        #expect(ModelDownloadPreflight.warnings(
            estimatedSizeBytes: 1_000, cachedPartialBytes: 0,
            availableBytes: margin, isNetworkExpensive: true
        ) == [.insufficientSpace(requiredBytes: 1_000 + margin, availableBytes: margin), .expensiveNetwork])
    }

    @Test("cached bytes reduce the space still needed")
    func resume() {
        #expect(ModelDownloadPreflight.warnings(
            estimatedSizeBytes: 1_000, cachedPartialBytes: 1_000,
            availableBytes: margin, isNetworkExpensive: false
        ).isEmpty)
    }

    @Test("unknown size or capacity never warns about space")
    func unknown() {
        #expect(ModelDownloadPreflight.warnings(
            estimatedSizeBytes: nil, cachedPartialBytes: 0,
            availableBytes: 0, isNetworkExpensive: false
        ).isEmpty)
        #expect(ModelDownloadPreflight.warnings(
            estimatedSizeBytes: 1_000, cachedPartialBytes: 0,
            availableBytes: nil, isNetworkExpensive: false
        ).isEmpty)
    }
}
