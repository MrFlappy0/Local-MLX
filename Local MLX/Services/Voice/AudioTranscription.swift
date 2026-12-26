import Foundation
import Observation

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

    /// Languages offered for a recording, which need not match the interface language.
    static let languages = [
        "en-US", "fr-FR", "de-DE", "es-ES", "it-IT", "pt-BR",
        "zh-CN", "ja-JP", "ko-KR", "ru-RU", "ar-SA", "hi-IN",
    ]

    static func defaultLanguage(for locale: Locale) -> String {
        let code = locale.language.languageCode?.identifier ?? "en"
        return languages.first { $0.hasPrefix(code + "-") } ?? "en-US"
    }

    private(set) var phase = Phase.choosing
    private(set) var fileName = ""
    private(set) var text = ""
    private(set) var progress = 0.0
    private(set) var needsDownload = false
    var language: String

    @ObservationIgnored private var fileURL: URL?
    @ObservationIgnored private var task: Task<Void, Never>?

    init(language: String = AudioTranscription.defaultLanguage(for: .current)) {
        self.language = language
    }

    var modelName: String {
        AudioFileTranscriber.installedModel?.name ?? "Apple"
    }

    func choose(_ url: URL) {
        cancel()
        fileURL = url
        fileName = url.lastPathComponent
        text = ""
        phase = .ready
    }

    func checkDownload() async {
        needsDownload = await AudioFileTranscriber.needsAppleDownload(for: Locale(identifier: language))
    }

    func start() {
        guard let fileURL, phase != .working else { return }
        text = ""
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

    func cancel() {
        task?.cancel()
        task = nil
        if phase == .working { phase = .ready }
    }

    func report(_ error: any Error) {
        phase = .failed(error.localizedDescription)
    }

    /// The transcript as a document the next message can carry.
    func attachment() throws -> DocumentAttachment {
        let base = (fileName as NSString).deletingPathExtension
        return try LocalDocumentExtractor.parseTextDocument(
            data: Data(text.utf8),
            fileName: "\(base.isEmpty ? "Transcript" : base).txt",
            format: .plainText
        )
    }
}
