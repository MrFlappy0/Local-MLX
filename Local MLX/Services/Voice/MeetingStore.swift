import AVFoundation
import Observation

/// One recorded meeting: what was said and the notes written from it. The recording sits beside it.
nonisolated struct Meeting: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var title: String
    var createdAt = Date()
    var language: String
    var duration: Double = 0
    var transcript = ""
    var notes = ""
}

/// Meetings on this device, one folder each. Never synced, never in a backup.
@MainActor
@Observable
final class MeetingStore {
    static let shared = MeetingStore(
        directory: URL.applicationSupportDirectory.appending(path: "Local MLX/Meetings", directoryHint: .isDirectory)
    )

    private(set) var meetings: [Meeting] = []
    var errorMessage: String?

    @ObservationIgnored let directory: URL

    init(directory: URL) {
        self.directory = directory
        reload()
    }

    func audioURL(for id: UUID) -> URL {
        folder(id).appending(path: "recording.caf")
    }

    private func folder(_ id: UUID) -> URL {
        directory.appending(path: id.uuidString, directoryHint: .isDirectory)
    }

    private func metadataURL(_ id: UUID) -> URL {
        folder(id).appending(path: "meeting.json")
    }

    func reload() {
        let folders = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey, .creationDateKey]
        )) ?? []
        meetings = folders.compactMap { url -> Meeting? in
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .creationDateKey])
            guard values?.isDirectory == true, let id = UUID(uuidString: url.lastPathComponent) else { return nil }
            guard var meeting = read(id, createdAt: values?.creationDate ?? .now) else { return nil }
            meeting.id = id
            // The length is saved on Stop; a recording cut short by a quit has none.
            if meeting.duration == 0 { meeting.duration = recordedLength(id) }
            return meeting
        }
        .sorted { $0.createdAt > $1.createdAt }
    }

    private func read(_ id: UUID, createdAt: Date) -> Meeting? {
        let data: Data
        do {
            data = try Data(contentsOf: metadataURL(id))
        } catch CocoaError.fileReadNoSuchFile {
            return recover(id, createdAt: createdAt)
        } catch {
            // Locked or busy is not damaged: leave the details as they are.
            errorMessage = error.localizedDescription
            return nil
        }
        return (try? JSONDecoder().decode(Meeting.self, from: data)) ?? recover(id, createdAt: createdAt)
    }

    private func recordedLength(_ id: UUID) -> Double {
        guard let file = try? AVAudioFile(forReading: audioURL(for: id)) else { return 0 }
        return Double(file.length) / file.processingFormat.sampleRate
    }

    /// A recording outlives its details: a damaged file is kept aside and the meeting listed again.
    private func recover(_ id: UUID, createdAt: Date) -> Meeting? {
        guard FileManager.default.fileExists(atPath: audioURL(for: id).path) else { return nil }
        if FileManager.default.fileExists(atPath: metadataURL(id).path) {
            var damaged = folder(id).appending(path: "meeting.json.damaged")
            if FileManager.default.fileExists(atPath: damaged.path) { damaged.appendPathExtension(UUID().uuidString) }
            do {
                try FileManager.default.moveItem(at: metadataURL(id), to: damaged)
            } catch {
                // Never write over details that could not be set aside.
                errorMessage = error.localizedDescription
                return nil
            }
        }
        let meeting = Meeting(
            id: id,
            title: localizedString("Recovered Meeting"),
            createdAt: createdAt,
            language: SpokenLanguage.closest(to: SpokenLanguage.current)
        )
        try? write(meeting)
        return meeting
    }

    func add(_ meeting: Meeting) throws {
        try FileManager.default.createDirectory(at: folder(meeting.id), withIntermediateDirectories: true)
        var root = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try root.setResourceValues(values)
        try write(meeting)
        meetings.insert(meeting, at: 0)
    }

    /// Changes the latest version of a meeting. Does nothing once it is deleted, so late work
    /// never brings it back.
    func update(_ id: UUID, _ change: (inout Meeting) -> Void) {
        guard let index = meetings.firstIndex(where: { $0.id == id }) else { return }
        var meeting = meetings[index]
        change(&meeting)
        meetings[index] = meeting
        do {
            try write(meeting)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func delete(_ id: UUID) {
        guard meetings.contains(where: { $0.id == id }) else { return }
        do {
            try FileManager.default.removeItem(at: folder(id))
            meetings.removeAll { $0.id == id }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func write(_ meeting: Meeting) throws {
        var options: Data.WritingOptions = .atomic
        #if os(iOS)
        options.insert(.completeFileProtectionUnlessOpen)
        #endif
        try JSONEncoder().encode(meeting).write(to: metadataURL(meeting.id), options: options)
    }
}
