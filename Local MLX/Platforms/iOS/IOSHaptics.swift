#if os(iOS)
import UIKit

@MainActor
enum IOSHaptics {
    /// On unless the person turned it off, in the introduction or in Settings.
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: LocalMLXPreferenceKeys.hapticsEnabled) as? Bool ?? true
    }

    static func impactLight() {
        guard isEnabled else { return }
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
    }

    static func notifySuccess() {
        guard isEnabled else { return }
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
    }

    static func notifyWarning() {
        guard isEnabled else { return }
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.warning)
    }
}
#endif
