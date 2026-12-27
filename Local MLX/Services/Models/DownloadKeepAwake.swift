#if os(iOS)
import UIKit
#endif

/// Stops auto-lock from suspending a multi-gigabyte download, and asks for a
/// little extra time if the app is sent to the background. No effect on macOS.
struct DownloadKeepAwake {
    #if os(iOS)
    private let assertion: BackgroundAssertion

    init() {
        UIApplication.shared.isIdleTimerDisabled = true
        assertion = BackgroundAssertion("Model Download")
    }

    func end() {
        UIApplication.shared.isIdleTimerDisabled = false
        assertion.end()
    }
    #else
    func end() {}
    #endif
}
