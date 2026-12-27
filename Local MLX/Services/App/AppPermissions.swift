import AVFAudio
import EventKit
import Speech

/// The system permissions a person can grant ahead of time. Each one is asked only when they turn
/// its switch on; features that need one and don't have it still ask when they are used.
nonisolated enum AppPermission: String, CaseIterable, Identifiable, Sendable {
    case microphone
    case speech
    case calendar
    case reminders

    var id: String { rawValue }
}

nonisolated enum AppPermissionState: Equatable, Sendable {
    case notDetermined
    case granted
    case denied
}

nonisolated enum AppPermissions {
    static func state(of permission: AppPermission) -> AppPermissionState {
        switch permission {
        case .microphone:
            switch AVAudioApplication.shared.recordPermission {
            case .granted: .granted
            case .undetermined: .notDetermined
            default: .denied
            }
        case .speech:
            switch SFSpeechRecognizer.authorizationStatus() {
            case .authorized: .granted
            case .notDetermined: .notDetermined
            default: .denied
            }
        case .calendar:
            eventState(.event)
        case .reminders:
            eventState(.reminder)
        }
    }

    static func request(_ permission: AppPermission) async -> AppPermissionState {
        switch permission {
        case .microphone:
            _ = await AVAudioApplication.requestRecordPermission()
        case .speech:
            // The answer arrives on a background queue; this function is not tied to the main actor.
            await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { _ in continuation.resume() }
            }
        case .calendar:
            _ = try? await EKEventStore().requestFullAccessToEvents()
        case .reminders:
            _ = try? await EKEventStore().requestFullAccessToReminders()
        }
        return state(of: permission)
    }

    private static func eventState(_ type: EKEntityType) -> AppPermissionState {
        switch EKEventStore.authorizationStatus(for: type) {
        case .fullAccess: .granted
        case .notDetermined: .notDetermined
        default: .denied
        }
    }
}
