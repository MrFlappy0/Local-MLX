#if os(iOS)
import UIKit
#endif

/// Keeps a multi-gigabyte download going: no auto-lock while the app is open, and on iPhone and iPad
/// the right to carry on after it leaves the screen. No effect on macOS, which suspends neither.
@MainActor
struct DownloadKeepAwake {
    #if os(iOS)
    private let assertion: BackgroundAssertion
    private let continued: ContinuedDownload

    init(modelName: String, onExpiration: @escaping @MainActor () -> Void) {
        UIApplication.shared.isIdleTimerDisabled = true
        assertion = BackgroundAssertion("Model Download")
        continued = ContinuedDownload(title: modelName, onExpiration: onExpiration)
    }

    func report(_ fraction: Double?) {
        if let fraction { continued.report(fraction) }
    }

    func end(succeeded: Bool) {
        UIApplication.shared.isIdleTimerDisabled = false
        assertion.end()
        continued.end(succeeded: succeeded)
    }
    #else
    init(modelName: String, onExpiration: @escaping @MainActor () -> Void) {}
    func report(_ fraction: Double?) {}
    func end(succeeded: Bool) {}
    #endif
}
