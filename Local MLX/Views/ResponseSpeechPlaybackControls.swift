@preconcurrency import AVFoundation
import SwiftUI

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

/// A small, reusable control for reading an assistant response aloud on device.
struct ResponseSpeechPlaybackControls: View {
    let text: String
    var locale: Locale = .current

    @State private var synthesizer = AVSpeechSynthesizer()
    @State private var delegate = ResponseSpeechPlaybackDelegate()
    @State private var isSpeaking = false

    var body: some View {
        Button(
            isSpeaking ? "Stop Reading" : "Read Response",
            systemImage: isSpeaking ? "stop.fill" : "speaker.wave.2"
        ) {
            if isSpeaking {
                stopReading()
            } else {
                startReading()
            }
        }
        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSpeaking)
        .onAppear {
            delegate.onFinish = { isSpeaking = false }
            synthesizer.delegate = delegate
        }
        .onChange(of: text) {
            stopReading()
        }
        .onDisappear {
            stopReading()
            delegate.onFinish = nil
        }
    }

    private func startReading() {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else { return }
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: trimmedText)
        utterance.voice = AVSpeechSynthesisVoice(language: locale.identifier)
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    private func stopReading() {
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
    }
}
