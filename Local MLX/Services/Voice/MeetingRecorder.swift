import Accessibility
@preconcurrency import AVFoundation
import Observation

nonisolated enum MeetingRecordingError: LocalizedError, Equatable, Sendable {
    case microphoneDenied
    case cannotRecord

    var errorDescription: String? {
        switch self {
        case .microphoneDenied:
            localizedString("Microphone access is off for Local MLX. Allow it in System Settings to record a meeting.")
        case .cannotRecord:
            localizedString("The recording could not start. Check that a microphone is available.")
        }
    }
}

/// Records one meeting to a file. The format stays readable if the app stops in the middle.
@MainActor
@Observable
final class MeetingRecorder {
    static let shared = MeetingRecorder()

    enum State: Equatable {
        case idle
        case recording
        case paused
        /// A call or another app took the microphone; recording resumes by itself.
        case interrupted
    }

    private(set) var state = State.idle
    private(set) var elapsed = 0.0
    /// The last few seconds of loudness, from 0 to 1, oldest first.
    private(set) var levels: [Double] = []

    var isActive: Bool { state != .idle }

    /// Called when the system ends the recording. It must call `stop()`: recording again would
    /// start the file over.
    @ObservationIgnored var onEnd: (@MainActor () -> Void)?

    static let levelCount = 48

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var meter: Task<Void, Never>?
    @ObservationIgnored private var activity: (any NSObjectProtocol)?
    @ObservationIgnored private var isStarting = false
    @ObservationIgnored private var end: RecorderEnd?
    @ObservationIgnored private var reset: Task<Void, Never>?

    private init() {}

    func start(at url: URL) async throws {
        guard state == .idle, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }
        guard await AVAudioApplication.requestRecordPermission() else {
            throw MeetingRecordingError.microphoneDenied
        }
        ResponseSpeechCoordinator.shared.stop()

        do {
            #if os(iOS)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .default, options: [.allowBluetoothHFP])
            try session.setActive(true)
            #endif
            // IMA4 has a fixed packet size, so a file cut short still plays.
            let recorder = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatAppleIMA4,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1
            ])
            recorder.isMeteringEnabled = true
            let end = RecorderEnd { [weak self] in self?.onEnd?() }
            recorder.delegate = end
            self.end = end
            guard recorder.record() else { throw MeetingRecordingError.cannotRecord }
            self.recorder = recorder
        } catch {
            deactivateSession()
            throw MeetingRecordingError.cannotRecord
        }
        #if os(iOS)
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUnlessOpen],
            ofItemAtPath: url.path
        )
        #endif
        // A sleeping Mac would stop recording in the middle of a meeting.
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Recording a meeting")
        elapsed = 0
        levels = []
        state = .recording
        #if os(iOS)
        // After a reset of the audio system the recorder is dead and no delegate says so.
        reset = Task { [weak self] in
            let name = AVAudioSession.mediaServicesWereResetNotification
            for await _ in NotificationCenter.default.notifications(named: name).map({ _ in true }) {
                self?.onEnd?()
                return
            }
        }
        #endif
        meter = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                tick += 1
                self?.sample(retry: tick.isMultiple(of: 20))
            }
        }
    }

    private func sample(retry: Bool) {
        guard let recorder else { return }
        switch state {
        case .recording:
            guard recorder.isRecording else {
                state = .interrupted
                AccessibilityNotification.Announcement(localizedString("Interrupted, will resume")).post()
                return
            }
            recorder.updateMeters()
            elapsed = recorder.currentTime
            levels = Array((levels + [Self.level(decibels: recorder.averagePower(forChannel: 0))]).suffix(Self.levelCount))
        case .interrupted:
            if retry { resume() }
        case .paused, .idle:
            break
        }
    }

    func pause() {
        guard state != .idle else { return }
        recorder?.pause()
        state = .paused
    }

    func resume() {
        guard state == .paused || state == .interrupted, let recorder else { return }
        #if os(iOS)
        // Fails while a call holds the microphone.
        guard (try? AVAudioSession.sharedInstance().setActive(true)) != nil else { return }
        #endif
        if recorder.record() { state = .recording }
    }

    /// Closes the file and gives its length in seconds.
    @discardableResult
    func stop() -> Double {
        guard let recorder else { return 0 }
        meter?.cancel()
        meter = nil
        reset?.cancel()
        reset = nil
        // Stopping on purpose is not the system ending the recording.
        recorder.delegate = nil
        end = nil
        recorder.stop()
        self.recorder = nil
        deactivateSession()
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        state = .idle
        levels = []
        return elapsed
    }

    private func deactivateSession() {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    /// Maps −50 dB and below to silence, 0 dB to full.
    nonisolated static func level(decibels: Float) -> Double {
        min(max((Double(decibels) + 50) / 50, 0), 1)
    }
}

private final class RecorderEnd: NSObject, AVAudioRecorderDelegate {
    private let onEnd: @MainActor () -> Void

    init(onEnd: @escaping @MainActor () -> Void) {
        self.onEnd = onEnd
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in onEnd() }
    }

    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: (any Error)?) {
        Task { @MainActor in onEnd() }
    }
}
