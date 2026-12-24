#if os(iOS)
import UIKit
#endif

/// Stops auto-lock from suspending a multi-gigabyte download, and asks for a
/// little extra time if the app is sent to the background. No effect on macOS.
struct DownloadKeepAwake {
    #if os(iOS)
    private let backgroundTask: UIBackgroundTaskIdentifier

    init() {
        UIApplication.shared.isIdleTimerDisabled = true
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Model Download")
    }

    func end() {
        UIApplication.shared.isIdleTimerDisabled = false
        if backgroundTask != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTask)
        }
    }
    #else
    func end() {}
    #endif
}
