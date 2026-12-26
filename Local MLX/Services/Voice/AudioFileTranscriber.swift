@preconcurrency import AVFoundation
import Speech
#if os(iOS)
import UIKit
#endif

nonisolated enum AudioTranscriptionError: LocalizedError, Equatable, Sendable {
    case unreadable
    case noSpeech
    case appleTranscriberUnavailable
    case unsupportedLanguage
    case interrupted

    var errorDescription: String? {
        switch self {
        case .unreadable:
            localizedString("This audio file could not be read.")
        case .noSpeech:
            localizedString("No speech was found in this file.")
        case .appleTranscriberUnavailable:
            localizedString("Apple's transcriber isn't available on this device. Install a Whisper model in Voice settings.")
        case .unsupportedLanguage:
            localizedString("Apple's transcriber doesn't support this language. Install a Whisper model in Voice settings.")
        case .interrupted:
            localizedString("Transcription stopped because Local MLX left the foreground.")
        }
    }
}

/// Turns a recording into text on this device: with the dictation model the user installed,
/// otherwise with Apple's transcriber.
@MainActor
enum AudioFileTranscriber {
    static var installedModel: VoiceModel? {
        VoiceModelStore.shared.selectedModel(of: .dictation)
    }

    /// Apple keeps one speech model per language and downloads it on first use.
    static func needsAppleDownload(for locale: Locale) async -> Bool {
        guard installedModel == nil, SpeechTranscriber.isAvailable,
              let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale)
        else { return false }
        let transcriber = SpeechTranscriber(locale: supported, preset: .transcription)
        return await AssetInventory.status(forModules: [transcriber]) != .installed
    }

    /// `onProgress` receives the share of the file done and the text so far.
    static func transcribe(
        _ url: URL,
        locale: Locale,
        onProgress: @MainActor (Double, String) -> Void
    ) async throws -> String {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }

        let text = if let model = installedModel {
            try await transcribe(url, with: model, locale: locale, onProgress: onProgress)
        } else {
            try await transcribeWithApple(url, locale: locale, onProgress: onProgress)
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AudioTranscriptionError.noSpeech }
        return trimmed
    }

    private static func transcribe(
        _ url: URL,
        with model: VoiceModel,
        locale: Locale,
        onProgress: @MainActor (Double, String) -> Void
    ) async throws -> String {
        let directory = VoiceModelStore.shared.directory(for: model)
        guard let reader = try? AudioChunkReader(url: url) else { throw AudioTranscriptionError.unreadable }
        defer { Task { await NeuralVoiceEngine.shared.unload() } }

        var parts: [String] = []
        while let chunk = try await reader.next() {
            try Task.checkCancellation()
            #if os(iOS)
            // iOS does not allow GPU work from a background app.
            guard UIApplication.shared.applicationState != .background else {
                throw AudioTranscriptionError.interrupted
            }
            #endif
            // Whisper invents words for silence.
            if AudioChunking.level(of: chunk.samples) > 0.001 {
                let part = try await NeuralVoiceEngine.shared.transcribe(
                    chunk.samples,
                    with: model,
                    directory: directory,
                    languageCode: locale.language.languageCode?.identifier
                )
                if !part.isEmpty { parts.append(part) }
            }
            onProgress(chunk.fraction, parts.joined(separator: " "))
        }
        return parts.joined(separator: " ")
    }

    private static func transcribeWithApple(
        _ url: URL,
        locale: Locale,
        onProgress: @MainActor (Double, String) -> Void
    ) async throws -> String {
        guard SpeechTranscriber.isAvailable else { throw AudioTranscriptionError.appleTranscriberUnavailable }
        guard let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
            throw AudioTranscriptionError.unsupportedLanguage
        }
        guard let file = try? AVAudioFile(forReading: url) else { throw AudioTranscriptionError.unreadable }
        let duration = max(Double(file.length) / file.processingFormat.sampleRate, 0.1)

        let transcriber = SpeechTranscriber(locale: supported, preset: .transcription)
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        var text = ""
        do {
            try await analyzer.start(inputAudioFile: file, finishAfterFile: true)
            for try await result in transcriber.results {
                text += String(result.text.characters)
                onProgress(min(max(result.range.end.seconds / duration, 0), 1), text)
            }
            try Task.checkCancellation()
        } catch {
            await analyzer.cancelAndFinishNow()
            throw error
        }
        return text
    }
}
