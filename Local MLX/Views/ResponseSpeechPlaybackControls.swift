@preconcurrency import AVFoundation
import Observation
import SwiftUI

@MainActor
@Observable
final class ResponseSpeechCoordinator {
    static let shared = ResponseSpeechCoordinator()

    private(set) var activeMessageID: String?
    private(set) var errorMessage: String?
    /// How loud the reading is right now, from 0 to 1; the avatar moves with it.
    private(set) var outputLevel = 0.0
    @ObservationIgnored private var levelDecay: Task<Void, Never>?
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
            self?.closeMouth()
            self?.releaseAudioSession()
        }
        delegate.onWord = { [weak self] length in
            self?.pulse(min(1, 0.35 + Double(length) / 12))
        }
        synthesizer.delegate = delegate
    }

    /// Opens the mouth for one word of an Apple voice.
    private func pulse(_ level: Double) {
        guard activeMessageID != nil else { return }
        outputLevel = level
        levelDecay?.cancel()
        levelDecay = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(140))
            if !Task.isCancelled { self?.outputLevel = 0.12 }
        }
    }

    private func closeMouth() {
        levelDecay?.cancel()
        outputLevel = 0
    }

    func toggleSpeaking(id: String, markdownText: String, locale: Locale) {
        if activeMessageID == id {
            stop(id: id)
            return
        }
        startSpeaking(id: id, markdownText: markdownText, locale: locale)
    }

    func startSpeaking(id: String, markdownText: String, locale: Locale) {
        let segments = SpeechSegmenter.segments(
            markdown: markdownText,
            fallbackLanguageCode: SpokenLanguage.current.language.languageCode?.identifier ?? "en"
        )
        guard !segments.isEmpty else { return }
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

        // An installed voice reads a reply only when it knows all its languages;
        // Apple's voices cover the rest.
        if let model = VoiceModelStore.shared.selectedModel(of: .voice),
           segments.allSatisfy({ model.supports(languageCode: $0.languageCode) }) {
            activeMessageID = id
            player.speak(
                segments,
                with: model,
                directory: VoiceModelStore.shared.directory(for: model),
                onLevel: { [weak self] level in self?.outputLevel = level }
            ) { [weak self] failure in
                if let failure {
                    self?.errorMessage = localizedString("Speech playback could not be started: \(failure)", locale: locale)
                }
                if self?.activeMessageID == id {
                    self?.activeMessageID = nil
                    self?.releaseAudioSession()
                }
            }
            return
        }

        activeMessageID = id
        // Queued in order; the message is done when the last one is.
        for segment in segments {
            let utterance = AVSpeechUtterance(string: segment.text)
            utterance.voice = SystemVoice.voice(languageCode: segment.languageCode, preferred: SpokenLanguage.current)
            currentUtterance = ObjectIdentifier(utterance)
            synthesizer.speak(utterance)
        }
    }

    func stop(id: String? = nil) {
        if let id, activeMessageID != id { return }
        let wasSpeaking = activeMessageID != nil
        currentUtterance = nil
        synthesizer.stopSpeaking(at: .immediate)
        player.stop()
        activeMessageID = nil
        closeMouth()
        // Only when something was being read: the session may otherwise belong to dictation.
        if wasSpeaking { releaseAudioSession() }
        Task { await NeuralVoiceEngine.shared.unload() }
    }

    /// Lets other apps' audio come back to full volume.
    private func releaseAudioSession() {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    func dismissError() {
        errorMessage = nil
    }

    nonisolated static func plainSpeechText(from markdown: String) -> String {
        var text = markdown
        text = text.replacingOccurrences(of: #"```[\s\S]*?```"#, with: " ", options: .regularExpression)
        // Table rules, horizontal rules, list bullets and source numbers are noise when heard.
        text = text.replacingOccurrences(of: #"(?m)^\s*\|?[\s:|-]*-{3,}[\s:|-]*$"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?m)^\s*(?:[-*+•]|>)\s+"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "|", with: " ")
        text = text.replacingOccurrences(of: #"\s?\[\d{1,2}\](?!\()"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"`([^`]+)`"#, with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: #"!\[[^\]]*\]\([^)]+\)"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?m)^#{1,6}\s*"#, with: "", options: .regularExpression)
        // An address is read as its site name, not letter by letter.
        text = text.replacingOccurrences(
            of: #"https?://(?:www\.)?([^/\s]+)[^\s]*?(?=[.,;:!?)]*(?:\s|$))"#,
            with: "$1",
            options: .regularExpression
        )
        text = text.replacingOccurrences(of: #"[*_~]+"#, with: "", options: .regularExpression)
        // Voices read emoji by name, which breaks the sentence.
        text = String(String.UnicodeScalarView(text.unicodeScalars.filter {
            !$0.properties.isEmojiPresentation && !(0x1F000...0x1FAFF).contains($0.value) && $0.value != 0xFE0F
        }))
        return text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

@MainActor
private final class ResponseSpeechPlaybackDelegate: NSObject, AVSpeechSynthesizerDelegate {
    var onFinish: (@MainActor @Sendable (ObjectIdentifier) -> Void)?
    var onWord: (@MainActor @Sendable (Int) -> Void)?

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        willSpeakRangeOfSpeechString characterRange: NSRange,
        utterance: AVSpeechUtterance
    ) {
        let length = characterRange.length
        Task { @MainActor [weak self] in self?.onWord?(length) }
    }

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
    @Environment(\.locale) private var environmentLocale
    @State private var controlID = UUID().uuidString
    private let coordinator = ResponseSpeechCoordinator.shared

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
            coordinator.toggleSpeaking(id: controlID, markdownText: text, locale: environmentLocale)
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
