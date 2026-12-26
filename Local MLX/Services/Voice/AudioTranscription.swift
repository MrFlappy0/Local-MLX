@preconcurrency import AVFoundation
import Foundation
import Observation
import UniformTypeIdentifiers

/// The state of one "transcribe a file" sheet.
@MainActor
@Observable
final class AudioTranscription {
    enum Phase: Equatable {
        case choosing
        case ready
        case working
        case done
        case failed(String)
    }

    private(set) var phase = Phase.choosing
    private(set) var fileName = ""
    /// Length in seconds and size of the chosen recording, when the file tells.
    private(set) var duration: Double?
    private(set) var byteCount: Int64?
    private(set) var text = ""
    private(set) var summary = ""
    private(set) var isSummarizing = false
    private(set) var summaryError: String?
    private(set) var progress = 0.0
    private(set) var needsDownload = false
    var showsSummary = false
    var language: String

    @ObservationIgnored private var fileURL: URL?
    @ObservationIgnored private var task: Task<Void, Never>?

    init(language: String = SpokenLanguage.closest(to: SpokenLanguage.current)) {
        self.language = language
    }

    var modelName: String {
        AudioFileTranscriber.installedModel(for: Locale(identifier: language))?.name ?? "Apple"
    }

    var canSummarize: Bool {
        AppleModelAvailability.current == .available
    }

    /// What is on screen, and what "Copy" and "Add to Chat" take.
    var shownText: String {
        showsSummary && !summary.isEmpty ? summary : text
    }

    var wordCount: Int {
        var count = 0
        text.enumerateSubstrings(in: text.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in
            count += 1
        }
        return count
    }

    /// False when the file is not a recording.
    @discardableResult
    func choose(_ url: URL) -> Bool {
        guard UTType(filenameExtension: url.pathExtension)?.conforms(to: .audio) == true else { return false }
        cancel()
        fileURL = url
        fileName = url.lastPathComponent
        text = ""
        summary = ""
        summaryError = nil
        showsSummary = false
        phase = .ready
        readDetails(of: url)
        return true
    }

    private func readDetails(of url: URL) {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
        byteCount = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize.map(Int64.init)
        duration = (try? AVAudioFile(forReading: url)).map {
            Double($0.length) / $0.processingFormat.sampleRate
        }
    }

    func checkDownload() async {
        needsDownload = await AudioFileTranscriber.needsAppleDownload(for: Locale(identifier: language))
    }

    func start() {
        guard let fileURL, phase != .working else { return }
        text = ""
        summary = ""
        showsSummary = false
        progress = 0
        phase = .working
        task = Task {
            do {
                text = try await AudioFileTranscriber.transcribe(fileURL, locale: Locale(identifier: language)) { done, partial in
                    progress = done
                    text = partial
                }
                needsDownload = false
                phase = .done
            } catch {
                if !Task.isCancelled { phase = .failed(error.localizedDescription) }
            }
        }
    }

    /// Main points, decisions and next steps, written by Apple's on-device model.
    func summarize() {
        guard phase == .done, !isSummarizing else { return }
        isSummarizing = true
        summaryError = nil
        let transcript = text
        task = Task {
            defer { isSummarizing = false }
            do {
                let result = try await TextSummarizer.onDevice.summarize(
                    transcript,
                    instruction: "Summarize this recording: the main points, the decisions and the next steps. Write in the language of the transcript."
                )
                guard !Task.isCancelled, transcript == text else { return }
                summary = result
                showsSummary = true
            } catch {
                if !Task.isCancelled { summaryError = error.localizedDescription }
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        if phase == .working { phase = .ready }
    }

    func report(_ error: any Error) {
        phase = .failed(error.localizedDescription)
    }

    /// The shown text as a document the next message can carry.
    func attachment() throws -> DocumentAttachment {
        let base = (fileName as NSString).deletingPathExtension
        return try LocalDocumentExtractor.parseTextDocument(
            data: Data(shownText.utf8),
            fileName: "\(base.isEmpty ? "Transcript" : base).txt",
            format: .plainText
        )
    }
}
