#if os(iOS)
import UIKit

/// Extra time asked from iOS to finish work after the app leaves the screen. It is given back when
/// the work ends or when the time runs out: an assertion left open past that gets the app killed.
@MainActor
final class BackgroundAssertion {
    private var identifier = UIBackgroundTaskIdentifier.invalid

    init(_ name: String) {
        identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            self?.end()
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
#endif
