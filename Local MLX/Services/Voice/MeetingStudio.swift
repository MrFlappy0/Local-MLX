import Foundation
import Observation

/// Meetings being recorded, transcribed and written up. Work goes on when the screen is left.
@MainActor
@Observable
final class MeetingStudio {
    static let shared = MeetingStudio(store: .shared)

    enum Work: Equatable {
        case transcribing(progress: Double, text: String)
        case writingNotes
    }

    typealias Transcribe = @MainActor (URL, Locale, @MainActor (Double, String) -> Void) async throws -> String
    typealias WriteNotes = @MainActor (String) async throws -> String

    let store: MeetingStore
    let recorder = MeetingRecorder.shared
    let translation = TextTranslation()

    private(set) var work: [UUID: Work] = [:]
    private(set) var errors: [UUID: String] = [:]
    private(set) var recordingID: UUID?
    private(set) var recordingError: MeetingRecordingError?

    @ObservationIgnored private var tasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private let transcriber: Transcribe
    /// nil when no model on this device can write notes.
    @ObservationIgnored private let noteWriter: () -> WriteNotes?

    init(
        store: MeetingStore,
        transcriber: @escaping Transcribe = { url, locale, onProgress in
            try await AudioFileTranscriber.transcribe(url, locale: locale, onProgress: onProgress)
        },
        noteWriter: @escaping () -> WriteNotes? = {
            guard AppleModelAvailability.current == .available else { return nil }
            return { try await MeetingNotes.write(from: $0, using: .onDevice) }
        }
    ) {
        self.store = store
        self.transcriber = transcriber
        self.noteWriter = noteWriter
    }

    var canWriteNotes: Bool { noteWriter() != nil }

    // MARK: Recording

    /// Only call after the user confirmed that everyone agrees to be recorded.
    func startRecording(title: String, language: String) async {
        guard recordingID == nil else { return }
        recordingError = nil
        let meeting = Meeting(title: title, language: language)
        recordingID = meeting.id
        // The system can close the file by itself: keep what was recorded.
        recorder.onEnd = { [weak self] in self?.stopRecording() }
        do {
            try store.add(meeting)
            try await recorder.start(at: store.audioURL(for: meeting.id))
        } catch {
            recordingID = nil
            store.delete(meeting.id)
            recordingError = error as? MeetingRecordingError ?? .cannotRecord
        }
    }

    /// Saves the recording, then transcribes it and writes the notes.
    @discardableResult
    func stopRecording() -> UUID? {
        guard let id = recordingID else { return nil }
        let duration = recorder.stop()
        recordingID = nil
        store.update(id) { $0.duration = duration }
        transcribe(id)
        return id
    }

    // MARK: Text

    func transcribe(_ id: UUID) {
        guard let meeting = store.meetings.first(where: { $0.id == id }), id != recordingID else { return }
        run(id) { studio in
            studio.work[id] = .transcribing(progress: 0, text: "")
            let text = try await studio.transcriber(
                studio.store.audioURL(for: id),
                Locale(identifier: meeting.language)
            ) { progress, text in
                guard !Task.isCancelled else { return }
                studio.work[id] = .transcribing(progress: progress, text: text)
            }
            // A transcriber can finish its last piece after Cancel: keep what was there.
            try Task.checkCancellation()
            studio.store.update(id) {
                $0.transcript = text
                $0.notes = ""
            }
            try await studio.addNotes(to: id)
        }
    }

    func writeNotes(_ id: UUID) {
        run(id) { try await $0.addNotes(to: id) }
    }

    private func addNotes(to id: UUID) async throws {
        guard let transcript = store.meetings.first(where: { $0.id == id })?.transcript,
              !transcript.isEmpty,
              let write = noteWriter() else { return }
        work[id] = .writingNotes
        let notes = try await write(transcript)
        try Task.checkCancellation()
        store.update(id) { $0.notes = notes }
    }

    private func run(_ id: UUID, _ body: @escaping @MainActor (MeetingStudio) async throws -> Void) {
        guard tasks[id] == nil else { return }
        errors[id] = nil
        tasks[id] = Task {
            do {
                try await body(self)
            } catch {
                if !Task.isCancelled { errors[id] = error.localizedDescription }
            }
            // A cancelled task was already cleared, maybe replaced.
            guard !Task.isCancelled else { return }
            work[id] = nil
            tasks[id] = nil
        }
    }

    func cancel(_ id: UUID) {
        tasks[id]?.cancel()
        tasks[id] = nil
        work[id] = nil
    }

    /// Waits for the work on a meeting to end.
    func finish(_ id: UUID) async {
        await tasks[id]?.value
    }

    func delete(_ id: UUID) {
        guard id != recordingID else { return }
        cancel(id)
        errors[id] = nil
        store.delete(id)
    }
}
