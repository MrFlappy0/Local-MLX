import Foundation

nonisolated enum LocalSpeechPermission: String, Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
    case restricted
}

nonisolated struct LocalSpeechAuthorization: Equatable, Sendable {
    let speech: LocalSpeechPermission
    let microphone: LocalSpeechPermission

    var isAuthorized: Bool {
        speech == .authorized && microphone == .authorized
    }
}

nonisolated enum OnDeviceSpeechInputError: LocalizedError, Equatable, Sendable {
    case speechPermissionDenied
    case speechPermissionRestricted
    case microphonePermissionDenied
    case recordingInProgress
    case recognizerUnavailable
    case onDeviceRecognitionUnavailable(String)
    case noAudioInput
    case audioCaptureFailed(String)
    case recognitionFailed(String)

    var errorDescription: String? {
        switch self {
        case .speechPermissionDenied:
            localizedString("Speech recognition permission is off. Allow it in System Settings to dictate.")
        case .speechPermissionRestricted:
            localizedString("Speech recognition is restricted on this device.")
        case .microphonePermissionDenied:
            localizedString("Microphone permission is off. Allow it in System Settings to dictate.")
        case .recordingInProgress:
            localizedString("A meeting is being recorded. Stop it to use dictation.")
        case .recognizerUnavailable:
            localizedString("Speech recognition is temporarily unavailable. Try again later.")
        case .onDeviceRecognitionUnavailable(let locale):
            localizedString("On-device speech recognition is unavailable for \(locale). No network recognition was started.")
        case .noAudioInput:
            localizedString("No microphone input is available.")
        case .audioCaptureFailed(let detail):
            localizedString("Local MLX couldn't start microphone capture: \(detail)")
        case .recognitionFailed(let detail):
            localizedString("On-device speech recognition failed: \(detail)")
        }
    }
}

/// Writes dictated words into a draft the user may keep editing while speaking or waiting.
nonisolated struct DictationDraft {
    private var base: String
    private var written: String
    private var words = ""

    init(_ draft: String) {
        base = draft
        written = draft
    }

    /// `words` is everything recognized so far; `current` is the draft as it stands.
    mutating func merging(_ words: String, into current: String) -> String {
        if current != written {
            // Edited meanwhile: keep the edit and replace only what dictation had added.
            base = current
            if !self.words.isEmpty, let range = base.range(of: self.words, options: .backwards) {
                base.removeSubrange(range)
            }
        }
        self.words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        written = OnDeviceSpeechInput.insertingRecognizedText(words, into: base)
        return written
    }
}
