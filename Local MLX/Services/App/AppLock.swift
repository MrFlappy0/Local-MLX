import Foundation
import LocalAuthentication
import Observation
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Asks the person to prove they own the device. Injected so tests never show a system prompt.
protocol DeviceAuthenticating {
    /// False when the device has no passcode or password.
    func isAvailable() -> Bool
    func authenticate(reason: String) async -> Bool
}

/// Face ID or Touch ID, with the device passcode or password as the fallback.
struct LocalDeviceAuthenticator: DeviceAuthenticating {
    func isAvailable() -> Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }
}

/// Whether the app is locked, and the only ways in and out of that state.
@Observable
final class AppLock {
    enum ChangeResult: Equatable {
        case changed
        case cancelled
        /// The device has no passcode or password.
        case unavailable
    }

    static let shared = AppLock(
        authenticator: LocalDeviceAuthenticator(),
        isEnabled: UserDefaults.standard.bool(forKey: LocalMLXPreferenceKeys.appLockEnabled),
        save: { isEnabled in
            UserDefaults.standard.set(isEnabled, forKey: LocalMLXPreferenceKeys.appLockEnabled)
            if isEnabled {
                Task { await SpotlightIndexer.update([], enabled: false) }
            }
        }
    )

    private(set) var isEnabled: Bool
    private(set) var isLocked: Bool
    private(set) var isAuthenticating = false
    private(set) var isScreenLocked = false

    @ObservationIgnored private let authenticator: any DeviceAuthenticating
    @ObservationIgnored private let save: (Bool) -> Void
    @ObservationIgnored private var hasPromptedSinceLock = false
    @ObservationIgnored private var lockCount = 0
    @ObservationIgnored private var isMonitoring = false
    #if os(macOS)
    @ObservationIgnored private var screenObserver: ScreenLockObserver?
    #endif

    init(authenticator: any DeviceAuthenticating, isEnabled: Bool, save: @escaping (Bool) -> Void = { _ in }) {
        self.authenticator = authenticator
        self.isEnabled = isEnabled
        self.isLocked = isEnabled
        self.save = save
    }

    var canAuthenticate: Bool {
        authenticator.isAvailable()
    }

    func lock() {
        guard isEnabled else { return }
        isLocked = true
        hasPromptedSinceLock = false
        lockCount += 1
    }

    /// The prompt shown on its own, once per lock, so cancelling it does not bring it straight back.
    func unlockAutomatically(reason: String) async {
        guard !hasPromptedSinceLock, !isScreenLocked else { return }
        await unlock(reason: reason)
    }

    func unlock(reason: String) async {
        guard isLocked, !isAuthenticating else { return }
        hasPromptedSinceLock = true
        isAuthenticating = true
        defer { isAuthenticating = false }
        let attempt = lockCount
        // A success that arrives after the app was locked again does not count.
        guard await authenticator.authenticate(reason: reason), attempt == lockCount else { return }
        isLocked = false
    }

    /// Turning the lock on or off requires authenticating.
    func setEnabled(_ enabled: Bool, reason: String) async -> ChangeResult {
        guard enabled != isEnabled else { return .changed }
        guard !isAuthenticating else { return .cancelled }
        guard authenticator.isAvailable() else { return .unavailable }
        isAuthenticating = true
        defer { isAuthenticating = false }
        guard await authenticator.authenticate(reason: reason) else { return .cancelled }
        isEnabled = enabled
        isLocked = false
        save(enabled)
        return .changed
    }

    func screenDidLock() {
        isScreenLocked = true
        lock()
    }

    func screenDidUnlock() {
        isScreenLocked = false
    }

    /// Locks when the person leaves the app: background on iOS; hidden app or locked screen on Mac.
    func startMonitoring() {
        guard !isMonitoring else { return }
        isMonitoring = true
        #if os(macOS)
        lockOn(NSApplication.didHideNotification, from: .default)
        lockOn(NSWorkspace.sessionDidResignActiveNotification, from: NSWorkspace.shared.notificationCenter)
        screenObserver = ScreenLockObserver(lock: self)
        #else
        lockOn(UIApplication.didEnterBackgroundNotification, from: .default)
        #endif
    }

    private func lockOn(_ name: Notification.Name, from center: NotificationCenter) {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            // Synchronous, so the app is locked before the system takes its snapshot.
            MainActor.assumeIsolated { self?.lock() }
        }
    }
}

#if os(macOS)
/// Screen lock notices are held back while the app is inactive unless immediate delivery is asked for.
private final class ScreenLockObserver: NSObject {
    private weak var lock: AppLock?

    init(lock: AppLock) {
        self.lock = lock
        super.init()
        let center = DistributedNotificationCenter.default()
        center.addObserver(
            self,
            selector: #selector(screenLocked),
            name: Notification.Name("com.apple.screenIsLocked"),
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
        center.addObserver(
            self,
            selector: #selector(screenUnlocked),
            name: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
    }

    @objc private func screenLocked() {
        lock?.screenDidLock()
    }

    @objc private func screenUnlocked() {
        lock?.screenDidUnlock()
    }
}
#endif
