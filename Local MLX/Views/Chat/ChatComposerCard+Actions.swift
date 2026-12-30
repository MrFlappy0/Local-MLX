import SwiftUI

/// Dictation, then the one button that stops, talks or sends.
extension ChatComposerCard {
    @ViewBuilder
    var actionButtons: some View {
        if let onVoiceInput {
            Button { onVoiceInput($text) } label: {
                Label(
                    isVoiceInputActive ? "Stop Dictation" : "Dictate a message",
                    systemImage: isVoiceInputActive ? "waveform" : "mic"
                )
                .font(.body.weight(.medium))
            }
            .buttonStyle(.gaugeIcon(isActive: isVoiceInputActive))
            .disabled(!isEnabled)
            .accessibilityLabel(isVoiceInputActive ? "Stop Dictation" : "Dictate a message")
            .accessibilityValue(isVoiceInputActive ? "Listening" : "Not listening")
            .help(isVoiceInputActive ? "Stop Dictation" : "Dictate a message")
        }

        primaryButton
    }

    /// One button, so the symbol morphs from a state to the next.
    private var primaryButton: some View {
        let offersVoice = !isGenerating && offersVoiceConversation
        let sends = !isGenerating && !offersVoice
        let title: LocalizedStringKey = isGenerating
            ? "Stop Generation"
            : offersVoice ? "Start a voice conversation" : "Send Message"
        return Button {
            if isGenerating {
                onStop()
            } else if offersVoice {
                onVoiceConversation?()
            } else {
                handleSubmit()
            }
        } label: {
            Image(systemName: isGenerating ? "stop.fill" : offersVoice ? "waveform" : "arrow.up")
        }
        .buttonStyle(ComposerPrimaryButtonStyle(kind: isGenerating ? .stop : .send))
        // Greyed until there is something to send, so it does not read as ready.
        .disabled(offersVoice ? isStopJustReplaced : sends && !canSend)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityHint(sends ? Text("Sends the message to the selected local model.") : Text(verbatim: ""))
        .keyboardShortcut(sends ? KeyboardShortcut(.return, modifiers: .command) : nil)
    }
}
