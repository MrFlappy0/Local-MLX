import SwiftUI

/// The message field, its keys and the slash suggestions it drives.
extension ChatComposerCard {
    var isCommandPopupVisible: Bool {
        isEnabled && !isCommandPopupDismissed && !slashSuggestions.isEmpty
    }

    var activeSuggestionIndex: Int {
        guard !slashSuggestions.isEmpty else { return 0 }
        return min(max(selectedSuggestionIndex, 0), slashSuggestions.count - 1)
    }

    var messageField: some View {
        TextField("Ask Local MLX anything", text: $text, axis: .vertical)
            // One line while empty, so the field leaves room for the chat.
            .lineLimit(1...8)
            .textFieldStyle(.plain)
            .focused($isMessageFieldFocused)
            .disabled(!isEnabled)
            .submitLabel(.send)
            .onSubmit {
                handleSubmit()
            }
            .onKeyPress(.downArrow) {
                guard isCommandPopupVisible, !slashSuggestions.isEmpty else { return .ignored }
                selectedSuggestionIndex = (activeSuggestionIndex + 1) % slashSuggestions.count
                return .handled
            }
            .onKeyPress(.upArrow) {
                if text.isEmpty, !isGenerating, !isEditing {
                    onEditPrevious()
                    return .handled
                }
                guard isCommandPopupVisible, !slashSuggestions.isEmpty else { return .ignored }
                selectedSuggestionIndex = (activeSuggestionIndex - 1 + slashSuggestions.count) % slashSuggestions.count
                return .handled
            }
            .onKeyPress(.tab) {
                guard isCommandPopupVisible, !slashSuggestions.isEmpty else { return .ignored }
                let suggestion = slashSuggestions[activeSuggestionIndex]
                completeSuggestion(suggestion, forceInsertOnly: true)
                return .handled
            }
            .onKeyPress(.escape) {
                if !isCommandPopupVisible, isGenerating {
                    onStop()
                    return .handled
                }
                if !isCommandPopupVisible, isEditing {
                    onCancelEdit()
                    return .handled
                }
                guard isCommandPopupVisible else { return .ignored }
                isCommandPopupDismissed = true
                return .handled
            }
            .onChange(of: text) { _, _ in
                isCommandPopupDismissed = false
                selectedSuggestionIndex = 0
            }
            .onChange(of: focusTrigger) { _, _ in
                isMessageFieldFocused = true
            }
            .onChange(of: isMessageFieldFocused) { _, isFocused in
                if isFocused { onActivity() }
            }
            .padding(.top, LocalMLXTheme.Spacing.xs)
            .accessibilityLabel("Message")
            .accessibilityHint("Enter a message or slash command for the selected local model.")
    }

    func handleSubmit() {
        guard canSend else { return }

        if isCommandPopupVisible, !slashSuggestions.isEmpty {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed == "/" {
                completeSuggestion(slashSuggestions[activeSuggestionIndex], forceInsertOnly: false)
                return
            }
            if case .unknownCommand = SlashCommandParser.parse(trimmed),
               let highlighted = slashSuggestions[safe: activeSuggestionIndex]
            {
                completeSuggestion(highlighted, forceInsertOnly: false)
                return
            }
        }

        onSend()
    }

    func completeSuggestion(_ suggestion: SlashCommandSuggestion, forceInsertOnly: Bool) {
        text = suggestion.insertionText
        isMessageFieldFocused = true
        if !forceInsertOnly && suggestion.executesImmediately {
            isCommandPopupDismissed = true
            onSend()
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
