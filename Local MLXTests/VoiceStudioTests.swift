import AVFoundation
import Testing
@testable import Local_MLX

@MainActor
@Suite("Voice studio")
struct VoiceStudioTests {
    private let directory = FileManager.default.temporaryDirectory.appending(path: "Meetings-\(UUID().uuidString)")

    private func meeting(_ title: String = "Weekly", in store: MeetingStore) throws -> Meeting {
        let meeting = Meeting(title: title, language: "en-US")
        try store.add(meeting)
        try Data([0]).write(to: store.audioURL(for: meeting.id))
        return meeting
    }

    @Test func meetingsSurviveARestartAndStayOutOfBackups() throws {
        let store = MeetingStore(directory: directory)
        let added = try meeting(in: store)
        store.update(added.id) { $0.transcript = "Hello" }

        let reloaded = MeetingStore(directory: directory)
        #expect(reloaded.meetings.map(\.transcript) == ["Hello"])
        #expect(try directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }

    @Test func aDamagedDetailsFileKeepsTheRecording() throws {
        let added = try meeting(in: MeetingStore(directory: directory))
        let folder = directory.appending(path: added.id.uuidString)
        try Data("{".utf8).write(to: folder.appending(path: "meeting.json"))

        let reloaded = MeetingStore(directory: directory)
        #expect(reloaded.meetings.map(\.id) == [added.id])
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: "meeting.json.damaged").path))
        #expect(FileManager.default.fileExists(atPath: reloaded.audioURL(for: added.id).path))
    }

    @Test func detailsThatCannotBeReadAreLeftAlone() throws {
        let added = try meeting(in: MeetingStore(directory: directory))
        // A folder in place of the file: reading fails although nothing is damaged.
        let details = directory.appending(path: added.id.uuidString).appending(path: "meeting.json")
        try FileManager.default.removeItem(at: details)
        try FileManager.default.createDirectory(at: details, withIntermediateDirectories: false)

        let reloaded = MeetingStore(directory: directory)
        #expect(reloaded.meetings.isEmpty)
        #expect(reloaded.errorMessage != nil)
        #expect(try details.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true)
    }

    @Test func aRecordingCutShortGetsItsLengthFromTheFile() throws {
        let store = MeetingStore(directory: directory)
        let added = try meeting(in: store)
        try FileManager.default.removeItem(at: store.audioURL(for: added.id))
        do {
            let file = try AVAudioFile(forWriting: store.audioURL(for: added.id), settings: [
                AVFormatIDKey: kAudioFormatAppleIMA4,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1
            ])
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 16_000))
            buffer.frameLength = 16_000
            try file.write(from: buffer)
        }

        let length = try #require(MeetingStore(directory: directory).meetings.first?.duration)
        #expect(abs(length - 1) < 0.1)
    }

    @Test func cancellingKeepsTheEarlierTranscriptAndNotes() async throws {
        let store = MeetingStore(directory: directory)
        let added = try meeting(in: store)
        store.update(added.id) {
            $0.transcript = "old"
            $0.notes = "old notes"
        }
        let studio = MeetingStudio(
            store: store,
            transcriber: { _, _, onProgress in
                // Cancelled during the last piece, which still ends.
                withUnsafeCurrentTask { $0?.cancel() }
                onProgress(1, "late")
                return "new"
            },
            noteWriter: { nil }
        )
        studio.transcribe(added.id)
        await studio.finish(added.id)

        #expect(store.meetings.first?.transcript == "old")
        #expect(store.meetings.first?.notes == "old notes")
        #expect(studio.work[added.id] != .transcribing(progress: 1, text: "late"))
    }

    @Test func aChangeOfScriptIsATranslation() {
        func same(_ first: String, _ second: String) -> Bool {
            TextTranslation.isSameLanguage(Locale.Language(identifier: first), Locale.Language(identifier: second))
        }
        #expect(same("en", "en-GB"))
        #expect(!same("zh-Hans", "zh-TW"))
        #expect(!same("fr", "en"))
    }

    @Test func lateWorkDoesNotBringADeletedMeetingBack() throws {
        let store = MeetingStore(directory: directory)
        let added = try meeting(in: store)
        store.delete(added.id)
        store.update(added.id) { $0.notes = "late" }

        #expect(store.meetings.isEmpty)
        #expect(MeetingStore(directory: directory).meetings.isEmpty)
    }

    @Test func transcribingAlsoWritesTheNotes() async throws {
        let store = MeetingStore(directory: directory)
        let added = try meeting(in: store)
        let studio = MeetingStudio(
            store: store,
            transcriber: { _, locale, _ in "said in \(locale.identifier)" },
            noteWriter: { { "notes of \($0)" } }
        )
        studio.transcribe(added.id)
        await studio.finish(added.id)

        #expect(store.meetings.first?.transcript == "said in en-US")
        #expect(store.meetings.first?.notes == "notes of said in en-US")
        #expect(studio.work.isEmpty)
    }

    @Test func aFailureKeepsTheRecordingAndSaysWhy() async throws {
        let store = MeetingStore(directory: directory)
        let added = try meeting(in: store)
        let studio = MeetingStudio(
            store: store,
            transcriber: { _, _, _ in throw AudioTranscriptionError.noSpeech },
            noteWriter: { nil }
        )
        studio.transcribe(added.id)
        await studio.finish(added.id)

        #expect(studio.errors[added.id] == AudioTranscriptionError.noSpeech.errorDescription)
        #expect(FileManager.default.fileExists(atPath: store.audioURL(for: added.id).path))
    }

    @Test func notesOfALongMeetingKeepDecisionsAndActions() async throws {
        let prompts = Prompts()
        let summarizer = TextSummarizer(respond: { await prompts.answer($0) }, pieceLength: 100)
        _ = try await MeetingNotes.write(from: String(repeating: "We decided. ", count: 30), using: summarizer)

        let sent = await prompts.sent
        #expect(sent.count > 1)
        #expect(sent.dropLast().allSatisfy { $0.hasPrefix(MeetingNotes.pieceInstruction) })
        #expect(sent.last?.hasPrefix(MeetingNotes.instruction) == true)
    }

    @Test func translationKeepsTheParagraphs() {
        let text = "One two.\n\nThree " + String(repeating: "word ", count: 20)
        let layout = TranslationSegments.split(text, maximumLength: 40)
        #expect(layout.count == 3)
        #expect(layout[1].isEmpty)
        #expect(layout[2].count > 1)
        #expect(layout.joined().allSatisfy { $0.count <= 40 })

        let joined = TranslationSegments.join(layout.joined().map { $0.uppercased() }, like: layout)
        #expect(joined == text.uppercased().trimmingCharacters(in: .whitespaces))
    }
}

private actor Prompts {
    private(set) var sent: [String] = []

    func answer(_ prompt: String) -> String {
        sent.append(prompt)
        return "point"
    }
}
