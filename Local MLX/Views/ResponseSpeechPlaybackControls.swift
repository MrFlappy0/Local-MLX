@preconcurrency import AVFoundation
import Observation
import SwiftUI

@MainActor
@Observable
final class ResponseSpeechCoordinator {
    static let shared = ResponseSpeechCoordinator()

    private(set) var activeMessageID: String?
    private(set) var errorMessage: String?
    private let synthesizer = AVSpeechSynthesizer()
    private let delegate = ResponseSpeechPlaybackDelegate()

    private init() {
        delegate.onFinish = { [weak self] in
            self?.activeMessageID = nil
        }
        synthesizer.delegate = delegate
    }

    func toggleSpeaking(id: String, markdownText: String, locale: Locale) {
        if activeMessageID == id {
            stop(id: id)
            return
        }
        startSpeaking(id: id, markdownText: markdownText, locale: locale)
    }

    func startSpeaking(id: String, markdownText: String, locale: Locale) {
        let plainText = Self.plainSpeechText(from: markdownText)
        guard !plainText.isEmpty else { return }

        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
            try session.setActive(true)
        } catch {
            errorMessage = String(
                localized: "Speech playback could not be started: \(error.localizedDescription)"
            )
            return
        }
        #endif

        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: plainText)
        utterance.voice = AVSpeechSynthesisVoice(language: locale.identifier)
        activeMessageID = id
        synthesizer.speak(utterance)
    }

    func stop(id: String? = nil) {
        if let id, activeMessageID != id { return }
        synthesizer.stopSpeaking(at: .immediate)
        activeMessageID = nil
    }

    func dismissError() {
        errorMessage = nil
    }

    nonisolated static func plainSpeechText(from markdown: String) -> String {
        var text = markdown
        text = text.replacingOccurrences(of: #"```[\s\S]*?```"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"`([^`]+)`"#, with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: #"!\[[^\]]*\]\([^)]+\)"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?m)^#{1,6}\s*"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"[*_~]+"#, with: "", options: .regularExpression)
        return text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

@MainActor
private final class ResponseSpeechPlaybackDelegate: NSObject, AVSpeechSynthesizerDelegate {
    var onFinish: (@MainActor @Sendable () -> Void)?

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.onFinish?() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.onFinish?() }
    }
}

/// A shared control for reading an assistant response aloud on device (stopping any prior utterance and stripping Markdown).
struct ResponseSpeechPlaybackControls: View {
    let text: String
    var localeOverride: Locale? = nil

    @Environment(\.locale) private var environmentLocale
    @State private var controlID = UUID().uuidString
    private let coordinator = ResponseSpeechCoordinator.shared

    private var activeLocale: Locale {
        localeOverride ?? environmentLocale
    }

    private var isSpeaking: Bool {
        coordinator.activeMessageID == controlID
    }

    var body: some View {
        Button(
            isSpeaking ? "Stop Reading" : "Read Response",
            systemImage: isSpeaking ? "stop.fill" : "speaker.wave.2"
        ) {
            coordinator.toggleSpeaking(id: controlID, markdownText: text, locale: activeLocale)
        }
        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSpeaking)
        .onChange(of: text) {
            coordinator.stop(id: controlID)
        }
        .onDisappear {
            coordinator.stop(id: controlID)
        }
        .alert(
            "Error",
            isPresented: Binding(
                get: { coordinator.errorMessage != nil },
                set: { if !$0 { coordinator.dismissError() } }
            )
        ) {
            Button("OK", role: .cancel) {
                coordinator.dismissError()
            }
        } message: {
            if let errorMessage = coordinator.errorMessage {
                Text(errorMessage)
            }
        }
    }
}
