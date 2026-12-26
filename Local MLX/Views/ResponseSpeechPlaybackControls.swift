@preconcurrency import AVFoundation
import NaturalLanguage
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

    private let player = NeuralSpeechPlayer()
    private var currentUtterance: ObjectIdentifier?
    /// Lets dictation stop before something is read aloud.
    @ObservationIgnored var onWillSpeak: (() -> Void)?

    private init() {
        delegate.onFinish = { [weak self] utterance in
            // A late callback from a replaced utterance must not end the current one.
            guard self?.currentUtterance == utterance else { return }
            self?.currentUtterance = nil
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
        onWillSpeak?()

        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
            try session.setActive(true)
        } catch {
            errorMessage = localizedString(
                "Speech playback could not be started: \(error.localizedDescription)",
                locale: locale
            )
            return
        }
        #endif

        currentUtterance = nil
        synthesizer.stopSpeaking(at: .immediate)
        player.stop()

        // An installed voice reads the languages it knows; Apple's voices cover the rest.
        // A few words are too little to guess a language from: they keep the spoken one.
        let language = plainText.count >= 24 ? NLLanguageRecognizer.dominantLanguage(for: plainText) : nil
        let languageCode = language.map { String($0.rawValue.prefix(2)) } ?? SpokenLanguage.current.language.languageCode?.identifier ?? "en"
        if let model = VoiceModelStore.shared.selectedModel(of: .voice), model.supports(languageCode: languageCode) {
            activeMessageID = id
            player.speak(
                plainText,
                with: model,
                directory: VoiceModelStore.shared.directory(for: model),
                language: Locale(identifier: "en").localizedString(forLanguageCode: languageCode)
            ) { [weak self] failure in
                if let failure {
                    self?.errorMessage = localizedString("Speech playback could not be started: \(failure)", locale: locale)
                }
                if self?.activeMessageID == id { self?.activeMessageID = nil }
            }
            return
        }

        let utterance = AVSpeechUtterance(string: plainText)
        utterance.voice = SystemVoice.voice(languageCode: languageCode, preferred: SpokenLanguage.current)
        activeMessageID = id
        currentUtterance = ObjectIdentifier(utterance)
        synthesizer.speak(utterance)
    }

    func stop(id: String? = nil) {
        if let id, activeMessageID != id { return }
        currentUtterance = nil
        synthesizer.stopSpeaking(at: .immediate)
        player.stop()
        activeMessageID = nil
        Task { await NeuralVoiceEngine.shared.unload() }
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
    var onFinish: (@MainActor @Sendable (ObjectIdentifier) -> Void)?

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in self?.onFinish?(id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in self?.onFinish?(id) }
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

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private struct SpeechLabelStyle: LabelStyle {
        let isIconOnly: Bool

        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 6) {
                configuration.icon
                if !isIconOnly { configuration.title }
            }
        }
    }

    private var isSpeaking: Bool {
        coordinator.activeMessageID == controlID
    }

    var body: some View {
        Button {
            coordinator.toggleSpeaking(id: controlID, markdownText: text, locale: activeLocale)
        } label: {
            Label(
                isSpeaking ? "Stop Reading" : "Read Response",
                systemImage: isSpeaking ? "stop.fill" : "speaker.wave.2"
            )
            // Icon only on iPhone so the reply actions stay on one line.
            .labelStyle(SpeechLabelStyle(isIconOnly: horizontalSizeClass == .compact))
            .localMLXTouchTarget()
        }
        .buttonStyle(.borderless)
        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSpeaking)
        .onChange(of: text) {
            coordinator.stop(id: controlID)
        }
        .onDisappear {
            coordinator.stop(id: controlID)
        }
    }
}
