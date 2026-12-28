import SwiftUI

/// Dictation, then the one button that stops, talks or sends.
extension ChatComposerCard {
    @ViewBuilder
    var actionButtons: some View {
        if let onVoiceInput {
            Button { onVoiceInput($text) } label: {
                Image(systemName: isVoiceInputActive ? "waveform" : "mic")
                    .font(.body.weight(.medium))
                    .frame(width: iconButtonSize, height: iconButtonSize)
                    .background(isVoiceInputActive ? Color.orange.opacity(0.18) : .clear, in: Circle())
                    .foregroundStyle(isVoiceInputActive ? .orange : .secondary)
                    .localMLXTouchTarget()
            }
            .buttonStyle(.plain)
            #if os(macOS)
            .contentShape(Circle())
            #endif
            .disabled(!isEnabled)
            .accessibilityLabel(isVoiceInputActive ? "Stop Dictation" : "Dictate a message")
            .accessibilityValue(isVoiceInputActive ? "Listening" : "Not listening")
            .help(isVoiceInputActive ? "Stop Dictation" : "Dictate a message")
        }

        if isGenerating {
            Button(action: onStop) {
                Image(systemName: "stop.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: iconButtonSize, height: iconButtonSize)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .tint(.red)
            .help("Stop Generation")
            .accessibilityLabel("Stop Generation")
        } else if offersVoiceConversation, let onVoiceConversation {
            Button(action: onVoiceConversation) {
                Image(systemName: "waveform")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: iconButtonSize, height: iconButtonSize)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .tint(LocalMLXTheme.accent)
            .disabled(isStopJustReplaced)
            .help("Start a voice conversation")
            .accessibilityLabel("Start a voice conversation")
        } else {
            Button(action: handleSubmit) {
                Image(systemName: "arrow.up")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: iconButtonSize, height: iconButtonSize)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            // Grey until there is something to send, so it does not read as ready.
            .tint(canSend ? LocalMLXTheme.accent : .secondary)
            .disabled(!canSend)
            .accessibilityLabel("Send Message")
            .accessibilityHint("Sends the message to the selected local model.")
            .keyboardShortcut(.return, modifiers: .command)
        }
    }
}
