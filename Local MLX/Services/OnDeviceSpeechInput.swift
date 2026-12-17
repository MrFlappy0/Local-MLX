import Foundation
@preconcurrency import AVFoundation
@preconcurrency import Speech
import Observation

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
    case recognizerUnavailable
    case onDeviceRecognitionUnavailable(String)
    case noAudioInput
    case audioCaptureFailed(String)
    case recognitionFailed(String)

    var errorDescription: String? {
        switch self {
        case .speechPermissionDenied:
            String(localized: "Speech recognition permission is off. Allow it in System Settings to dictate.")
        case .speechPermissionRestricted:
            String(localized: "Speech recognition is restricted on this device.")
        case .microphonePermissionDenied:
            String(localized: "Microphone permission is off. Allow it in System Settings to dictate.")
        case .recognizerUnavailable:
            String(localized: "Speech recognition is temporarily unavailable. Try again later.")
        case .onDeviceRecognitionUnavailable(let locale):
            String(localized: "On-device speech recognition is unavailable for \(locale). No network recognition was started.")
        case .noAudioInput:
            String(localized: "No microphone input is available.")
        case .audioCaptureFailed(let detail):
            String(localized: "Local MLX couldn't start microphone capture: \(detail)")
        case .recognitionFailed(let detail):
            String(localized: "On-device speech recognition failed: \(detail)")
        }
    }
}

private nonisolated final class SendableRecognitionRequestBox: @unchecked Sendable {
    private let request: SFSpeechAudioBufferRecognitionRequest

    init(_ request: SFSpeechAudioBufferRecognitionRequest) {
        self.request = request
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        request.append(buffer)
    }
}

/// Captures microphone audio and transcribes it only when Apple's recognizer explicitly supports on-device use.
/// No request is made unless `requiresOnDeviceRecognition` can be honored.
@MainActor
@Observable
final class OnDeviceSpeechInput {
    enum State: Equatable {
        case idle
        case requestingAuthorization
        case listening
        case finishing
    }

    private(set) var state: State = .idle
    private(set) var transcript = ""
    private(set) var lastError: OnDeviceSpeechInputError?
    private(set) var authorization = LocalSpeechAuthorization(
        speech: .notDetermined,
        microphone: .notDetermined
    )

    var isListening: Bool { state == .listening }

    private let audioEngine = AVAudioEngine()
    private var recognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var transcriptHandler: (@MainActor @Sendable (String, Bool) -> Void)?
    private var existingDraft = ""
    private var activeSessionID: UUID?
    private var inputTapInstalled = false
    @ObservationIgnored
    nonisolated(unsafe) private var configObserver: NSObjectProtocol?

    deinit {
        if let configObserver {
            NotificationCenter.default.removeObserver(configObserver)
        }
    }

    /// Reads the current authorization states without prompting the user.
    func refreshAuthorization() -> LocalSpeechAuthorization {
        let speechPermission: LocalSpeechPermission
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: speechPermission = .authorized
        case .denied: speechPermission = .denied
        case .restricted: speechPermission = .restricted
        case .notDetermined: speechPermission = .notDetermined
        @unknown default: speechPermission = .restricted
        }

        let microphonePermission: LocalSpeechPermission
        switch AVAudioApplication.shared.recordPermission {
        case .granted: microphonePermission = .authorized
        case .denied: microphonePermission = .denied
        case .undetermined: microphonePermission = .notDetermined
        @unknown default: microphonePermission = .restricted
        }

        authorization = LocalSpeechAuthorization(
            speech: speechPermission,
            microphone: microphonePermission
        )
        return authorization
    }

    /// Requests the two permissions only when called, normally after the user taps the microphone button.
    func requestAuthorization() async -> LocalSpeechAuthorization {
        guard state == .idle else {
            return refreshAuthorizationStatus()
        }
        state = .requestingAuthorization
        let result = await performAuthorizationRequest()
        if state == .requestingAuthorization {
            state = .idle
        }
        return result
    }

    private func performAuthorizationRequest() async -> LocalSpeechAuthorization {
        let speechPermission = await Self.requestSpeechPermission()
        let microphonePermission: LocalSpeechPermission
        if speechPermission == .authorized {
            microphonePermission = await requestMicrophonePermission()
        } else {
            microphonePermission = refreshMicrophonePermission()
        }

        authorization = LocalSpeechAuthorization(
            speech: speechPermission,
            microphone: microphonePermission
        )
        return authorization
    }

    /// Begins live dictation and sends each partial/final draft back to the caller.
    /// `existingText` is preserved; recognized words are appended to that draft as they arrive.
    func startListening(
        locale: Locale = .current,
        existingText: String = "",
        onTextChange: @escaping @MainActor @Sendable (String, Bool) -> Void
    ) async throws {
        guard state == .idle else { return }
        if recognitionTask != nil { cancelListening() }

        let activeRecognizer = SFSpeechRecognizer(locale: locale)
        guard let activeRecognizer, activeRecognizer.isAvailable else {
            state = .idle
            throw OnDeviceSpeechInputError.recognizerUnavailable
        }
        guard activeRecognizer.supportsOnDeviceRecognition else {
            state = .idle
            throw OnDeviceSpeechInputError.onDeviceRecognitionUnavailable(locale.identifier)
        }

        lastError = nil
        transcript = ""
        existingDraft = existingText
        transcriptHandler = onTextChange
        state = .requestingAuthorization
        authorization = await performAuthorizationRequest()
        guard !Task.isCancelled, state == .requestingAuthorization else {
            transcriptHandler = nil
            state = .idle
            return
        }
        guard authorization.speech == .authorized else {
            transcriptHandler = nil
            state = .idle
            if authorization.speech == .restricted {
                throw OnDeviceSpeechInputError.speechPermissionRestricted
            }
            throw OnDeviceSpeechInputError.speechPermissionDenied
        }
        guard authorization.microphone == .authorized else {
            transcriptHandler = nil
            state = .idle
            throw OnDeviceSpeechInputError.microphonePermissionDenied
        }

        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: [.duckOthers])
            try session.setActive(true)
        } catch {
            transcriptHandler = nil
            state = .idle
            throw OnDeviceSpeechInputError.audioCaptureFailed(error.localizedDescription)
        }
        #endif

        let inputNode = audioEngine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            deactivateAudioSession()
            transcriptHandler = nil
            state = .idle
            throw OnDeviceSpeechInputError.noAudioInput
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        request.addsPunctuation = true
        inputNode.removeTap(onBus: 0)
        let requestBox = SendableRecognitionRequestBox(request)
        do {
            try inputNode.installAudioTap(onBus: 0, bufferSize: 1_024, format: inputFormat) { buffer, _ in
                if let pcmBuffer = Self.makePCMBuffer(from: buffer) {
                    requestBox.append(pcmBuffer)
                }
            }
        } catch {
            deactivateAudioSession()
            transcriptHandler = nil
            state = .idle
            throw OnDeviceSpeechInputError.audioCaptureFailed(error.localizedDescription)
        }
        inputTapInstalled = true

        do {
            audioEngine.prepare()
            try audioEngine.start()
        } catch {
            stopAudioCapture(endRequest: true)
            deactivateAudioSession()
            transcriptHandler = nil
            state = .idle
            throw OnDeviceSpeechInputError.audioCaptureFailed(error.localizedDescription)
        }

        let sessionID = UUID()
        activeSessionID = sessionID
        recognizer = activeRecognizer
        recognitionRequest = request
        state = .listening
        if configObserver == nil {
            configObserver = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange,
                object: audioEngine,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.state == .listening else { return }
                    self.cancelListening()
                }
            }
        }
        recognitionTask = activeRecognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let errorMessage = error?.localizedDescription
            Task { @MainActor [weak self] in
                self?.receiveRecognitionUpdate(
                    text: text,
                    isFinal: isFinal,
                    errorMessage: errorMessage,
                    sessionID: sessionID
                )
            }
        }
    }

    /// Stops recording and lets Speech deliver its final on-device transcription (with a 2s safety timeout).
    func stopListening() {
        guard state == .listening else { return }
        state = .finishing
        stopAudioCapture(endRequest: true)
        deactivateAudioSession()
        let sessionSnapshot = activeSessionID
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard let self, self.state == .finishing, self.activeSessionID == sessionSnapshot else { return }
            self.cancelListening()
        }
    }

    /// Cancels a dictation session and discards any further partial results.
    func cancelListening() {
        if let configObserver {
            NotificationCenter.default.removeObserver(configObserver)
            self.configObserver = nil
        }
        stopAudioCapture(endRequest: true)
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
        recognizer = nil
        transcriptHandler = nil
        activeSessionID = nil
        state = .idle
        deactivateAudioSession()
    }

    /// Inserts the latest recognized text into an existing draft without duplicating spacing.
    func insertingRecognizedText(into draft: String) -> String {
        Self.insertingRecognizedText(transcript, into: draft)
    }

    static func insertingRecognizedText(_ transcript: String, into draft: String) -> String {
        let words = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return draft }
        guard !draft.isEmpty else { return words }
        let separator = draft.last?.isWhitespace == true ? "" : " "
        return draft + separator + words
    }

    private func receiveRecognitionUpdate(
        text: String?,
        isFinal: Bool,
        errorMessage: String?,
        sessionID: UUID
    ) {
        guard activeSessionID == sessionID else { return }

        if let text, !text.isEmpty {
            transcript = text
            let updatedDraft = Self.insertingRecognizedText(text, into: existingDraft)
            transcriptHandler?(updatedDraft, isFinal)
        }

        if let errorMessage {
            let error = OnDeviceSpeechInputError.recognitionFailed(errorMessage)
            lastError = error
            transcriptHandler = nil
            finishSession(sessionID: sessionID)
        } else if isFinal {
            transcriptHandler = nil
            finishSession(sessionID: sessionID)
        }
    }

    private func finishSession(sessionID: UUID) {
        guard activeSessionID == sessionID else { return }
        if let configObserver {
            NotificationCenter.default.removeObserver(configObserver)
            self.configObserver = nil
        }
        stopAudioCapture(endRequest: false)
        deactivateAudioSession()
        recognitionTask = nil
        recognitionRequest = nil
        recognizer = nil
        activeSessionID = nil
        state = .idle
    }

    private func stopAudioCapture(endRequest: Bool) {
        if audioEngine.isRunning { audioEngine.stop() }
        if inputTapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            inputTapInstalled = false
        }
        if endRequest { recognitionRequest?.endAudio() }
    }

    private func deactivateAudioSession() {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        #endif
    }

    private nonisolated static func makePCMBuffer(from readOnlyBuffer: AVReadOnlyAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let frameLength = AVAudioFrameCount(readOnlyBuffer.frameLength)
        guard frameLength > 0,
              let pcmBuffer = AVAudioPCMBuffer(pcmFormat: readOnlyBuffer.format, frameCapacity: frameLength) else {
            return nil
        }
        pcmBuffer.frameLength = frameLength

        readOnlyBuffer.withUnsafeAudioBufferList { sourceList in
            let sourceBuffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: sourceList))
            let destinationBuffers = UnsafeMutableAudioBufferListPointer(pcmBuffer.mutableAudioBufferList)
            let bufferCount = min(sourceBuffers.count, destinationBuffers.count)
            for index in 0..<bufferCount {
                guard let sourceData = sourceBuffers[index].mData,
                      let destinationData = destinationBuffers[index].mData else {
                    continue
                }
                let byteCount = min(
                    Int(sourceBuffers[index].mDataByteSize),
                    Int(destinationBuffers[index].mDataByteSize)
                )
                if byteCount > 0 {
                    destinationData.copyMemory(from: sourceData, byteCount: byteCount)
                    destinationBuffers[index].mDataByteSize = UInt32(byteCount)
                }
            }
        }

        return pcmBuffer
    }

    private nonisolated static func requestSpeechPermission() async -> LocalSpeechPermission {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                let permission: LocalSpeechPermission
                switch status {
                case .authorized: permission = .authorized
                case .denied: permission = .denied
                case .restricted: permission = .restricted
                case .notDetermined: permission = .notDetermined
                @unknown default: permission = .restricted
                }
                continuation.resume(returning: permission)
            }
        }
    }

    private func requestMicrophonePermission() async -> LocalSpeechPermission {
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            return .authorized
        case .denied:
            return .denied
        case .undetermined:
            return await AVAudioApplication.requestRecordPermission() ? .authorized : .denied
        @unknown default:
            return .restricted
        }
    }

    private func refreshMicrophonePermission() -> LocalSpeechPermission {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: .authorized
        case .denied: .denied
        case .undetermined: .notDetermined
        @unknown default: .restricted
        }
    }
}
