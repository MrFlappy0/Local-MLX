import Foundation
@preconcurrency import AVFoundation
@preconcurrency import Speech
import Observation
import Synchronization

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
    /// Loudness of the voice from 0 to 1, while listening for the end of a turn.
    private(set) var level = 0.0
    private(set) var lastError: OnDeviceSpeechInputError?
    private(set) var authorization = LocalSpeechAuthorization(
        speech: .notDetermined,
        microphone: .notDetermined
    )

    var isListening: Bool { state == .listening }
    /// Listening, or still turning the recording into text.
    var isActive: Bool { state == .listening || state == .finishing }

    private let audioEngine = AVAudioEngine()
    private var recognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var transcriptHandler: (@MainActor @Sendable (String, Bool) -> Void)?
    private var activeSessionID: UUID?
    private var inputTapInstalled = false
    private var recording: (model: VoiceModel, audio: RecordedSamples, sampleRate: Double, language: String?)?
    private var transcription: Task<Void, Never>?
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
            return refreshAuthorization()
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

    /// Begins live dictation and sends the words recognized so far back to the caller.
    /// With `endsOnSilence`, listening stops by itself once the speaker pauses.
    func startListening(
        locale: Locale = SpokenLanguage.current,
        endsOnSilence: Bool = false,
        onTextChange: @escaping @MainActor @Sendable (String, Bool) -> Void
    ) async throws {
        guard state == .idle else { return }
        // Dictation would take the microphone from the meeting recording.
        guard !MeetingRecorder.shared.isActive else { throw OnDeviceSpeechInputError.recordingInProgress }
        if recognitionTask != nil { cancelListening() }

        if let model = VoiceModelStore.shared.dictationModel(for: locale) {
            try await startRecording(with: model, locale: locale, endsOnSilence: endsOnSilence, onTextChange: onTextChange)
            return
        }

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
        let sessionID = UUID()
        let watcher = endsOnSilence ? EndOfSpeechWatcher() : nil
        do {
            try inputNode.installAudioTap(onBus: 0, bufferSize: 1_024, format: inputFormat) { @Sendable [weak self] buffer, _ in
                if let pcmBuffer = Self.makePCMBuffer(from: buffer) {
                    requestBox.append(pcmBuffer)
                    if let reading = watcher?.process(pcmBuffer) {
                        Task { @MainActor [weak self] in self?.receive(reading, sessionID: sessionID) }
                    }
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

        activeSessionID = sessionID
        recognizer = activeRecognizer
        recognitionRequest = request
        state = .listening
        watchAudioRouteChanges()
        recognitionTask = activeRecognizer.recognitionTask(with: request) { @Sendable [weak self] result, error in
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

    /// Records for an installed transcriber. Only the microphone permission is needed.
    private func startRecording(
        with model: VoiceModel,
        locale: Locale,
        endsOnSilence: Bool,
        onTextChange: @escaping @MainActor @Sendable (String, Bool) -> Void
    ) async throws {
        lastError = nil
        transcript = ""
        let sessionID = UUID()
        state = .requestingAuthorization
        let permission = await requestMicrophonePermission()
        guard !Task.isCancelled, state == .requestingAuthorization else {
            state = .idle
            return
        }
        guard permission == .authorized else {
            state = .idle
            throw OnDeviceSpeechInputError.microphonePermissionDenied
        }
        do {
            #if os(iOS)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: [.duckOthers])
            try session.setActive(true)
            #endif
            let inputNode = audioEngine.inputNode
            let inputFormat = inputNode.outputFormat(forBus: 0)
            guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
                throw OnDeviceSpeechInputError.noAudioInput
            }
            let audio = RecordedSamples()
            let watcher = endsOnSilence ? EndOfSpeechWatcher() : nil
            inputNode.removeTap(onBus: 0)
            try inputNode.installAudioTap(onBus: 0, bufferSize: 1_024, format: inputFormat) { @Sendable [weak self] buffer, _ in
                if let pcmBuffer = Self.makePCMBuffer(from: buffer) {
                    audio.append(pcmBuffer)
                    if let reading = watcher?.process(pcmBuffer) {
                        Task { @MainActor [weak self] in self?.receive(reading, sessionID: sessionID) }
                    }
                }
            }
            inputTapInstalled = true
            audioEngine.prepare()
            try audioEngine.start()
            recording = (model, audio, inputFormat.sampleRate, locale.language.languageCode?.identifier)
        } catch {
            stopAudioCapture(endRequest: false)
            deactivateAudioSession()
            state = .idle
            throw (error as? OnDeviceSpeechInputError) ?? .audioCaptureFailed(error.localizedDescription)
        }
        activeSessionID = sessionID
        transcriptHandler = onTextChange
        state = .listening
        watchAudioRouteChanges()
    }

    /// Unplugging the microphone must not leave the app listening to nothing.
    private func watchAudioRouteChanges() {
        guard configObserver == nil else { return }
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: audioEngine,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.state == .listening else { return }
                // What was already recorded for an installed model is still transcribed.
                if self.recording != nil { self.stopListening() } else { self.cancelListening() }
            }
        }
    }

    private func receive(_ reading: EndOfSpeechWatcher.Reading, sessionID: UUID) {
        guard activeSessionID == sessionID, state == .listening else { return }
        level = min(Double(reading.level) * 12, 1)
        switch reading.verdict {
        case nil: break
        case .finished: stopListening()
        // Transcribing silence would make up words.
        case .nothingHeard: cancelListening()
        }
    }

    private func transcribeRecording() {
        guard let recording else { return }
        self.recording = nil
        let sessionID = activeSessionID
        let directory = VoiceModelStore.shared.directory(for: recording.model)
        transcription = Task {
            do {
                let samples = try Self.resample(recording.audio.samples, from: recording.sampleRate, to: 16_000)
                let text = samples.isEmpty ? "" : try await NeuralVoiceEngine.shared.transcribe(
                    samples, with: recording.model, directory: directory, languageCode: recording.language
                )
                await NeuralVoiceEngine.shared.unload()
                guard !Task.isCancelled, let sessionID else { return }
                receiveRecognitionUpdate(text: text, isFinal: true, errorMessage: nil, sessionID: sessionID)
            } catch {
                await NeuralVoiceEngine.shared.unload()
                guard !Task.isCancelled, let sessionID else { return }
                receiveRecognitionUpdate(text: nil, isFinal: true, errorMessage: error.localizedDescription, sessionID: sessionID)
            }
        }
    }

    nonisolated static func resample(_ samples: [Float], from source: Double, to target: Double) throws -> [Float] {
        guard !samples.isEmpty, source != target else { return samples }
        guard let inputFormat = AVAudioFormat(standardFormatWithSampleRate: source, channels: 1),
              let outputFormat = AVAudioFormat(standardFormatWithSampleRate: target, channels: 1),
              let converter = AVAudioConverter(from: inputFormat, to: outputFormat),
              let input = AVAudioPCMBuffer(pcmFormat: inputFormat, frameCapacity: AVAudioFrameCount(samples.count)),
              let output = AVAudioPCMBuffer(
                pcmFormat: outputFormat,
                frameCapacity: AVAudioFrameCount(Double(samples.count) * target / source) + 1_024
              ) else {
            throw OnDeviceSpeechInputError.audioCaptureFailed("resampling")
        }
        input.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { input.floatChannelData![0].update(from: $0.baseAddress!, count: $0.count) }
        nonisolated(unsafe) var pending: AVAudioPCMBuffer? = input
        var conversionError: NSError?
        converter.convert(to: output, error: &conversionError) { _, status in
            defer { pending = nil }
            status.pointee = pending == nil ? .endOfStream : .haveData
            return pending
        }
        if let conversionError { throw conversionError }
        return Array(UnsafeBufferPointer(start: output.floatChannelData![0], count: Int(output.frameLength)))
    }

    /// Stops recording and lets Speech deliver its final on-device transcription (with a 2s safety timeout).
    func stopListening() {
        guard state == .listening else { return }
        state = .finishing
        stopAudioCapture(endRequest: true)
        deactivateAudioSession()
        if recording != nil {
            transcribeRecording()
            return
        }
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
        transcription?.cancel()
        transcription = nil
        recording = nil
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

    nonisolated static func insertingRecognizedText(_ transcript: String, into draft: String) -> String {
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
            transcriptHandler?(text, isFinal)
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
        level = 0
        if audioEngine.isRunning { audioEngine.stop() }
        if inputTapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            inputTapInstalled = false
        }
        if endRequest { recognitionRequest?.endAudio() }
    }

    private func deactivateAudioSession() {
        #if os(iOS)
        // A dictation that ends late must not take the session from a recording.
        guard !MeetingRecorder.shared.isActive else { return }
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
