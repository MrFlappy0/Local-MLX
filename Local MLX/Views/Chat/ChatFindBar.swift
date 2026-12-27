import SwiftUI

/// The compact search bar above the transcript.
struct ChatFindBar: View {
    private struct SearchKey: Equatable {
        let query: String
        let content: Int
    }

    @Bindable var find: ChatFindModel
    let viewModel: LocalChatViewModel

    @Environment(\.locale) private var locale
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField("Find in Conversation", text: $find.query)
                .textFieldStyle(.plain)
                .focused($isFieldFocused)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit {
                    find.showPrevious()
                    isFieldFocused = true
                }
                .accessibilityLabel("Find in Conversation")

            if !find.searchedQuery.isEmpty {
                Group {
                    if find.matches.isEmpty {
                        Text("No Results")
                    } else {
                        Text("\(find.currentIndex + 1) of \(find.matches.count)")
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
            }

            Button(action: find.showPrevious) {
                Label("Previous Match", systemImage: "chevron.up")
                    .labelStyle(.iconOnly)
                    .localMLXTouchTarget()
            }
            .buttonStyle(.borderless)
            .disabled(find.matches.isEmpty)
            .keyboardShortcut("g", modifiers: [.command, .shift])
            .help("Previous Match")

            Button(action: find.showNext) {
                Label("Next Match", systemImage: "chevron.down")
                    .labelStyle(.iconOnly)
                    .localMLXTouchTarget()
            }
            .buttonStyle(.borderless)
            .disabled(find.matches.isEmpty)
            .keyboardShortcut("g", modifiers: .command)
            .help("Next Match")

            Button("Done", action: find.close)
                .buttonStyle(.borderless)
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(LocalMLXTheme.cardBackground, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.medium, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.medium, style: .continuous)
                .strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
        }
        .frame(maxWidth: ChatStyle.columnWidth)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        #if os(macOS)
        .onExitCommand(perform: find.close)
        #endif
        .onChange(of: find.focusRequest, initial: true) { _, _ in
            // The field does not take focus in the same update that adds it.
            Task { isFieldFocused = true }
        }
        .task(id: searchKey) { await search() }
        .onChange(of: find.target) { _, target in
            guard target != nil else { return }
            AccessibilityNotification.Announcement(
                localizedString("\(find.currentIndex + 1) of \(find.matches.count)", locale: locale)
            )
            .post()
        }
    }

    /// Changes with the query and the messages. The reply being streamed is left out, so that the
    /// chat is not searched again for every fragment.
    private var searchKey: SearchKey {
        let messages = viewModel.messages
        var hasher = Hasher()
        hasher.combine(messages.count)
        for message in viewModel.isGenerating ? messages.dropLast() : messages[...] {
            hasher.combine(message.id)
            hasher.combine(message.content.utf8.count)
        }
        return SearchKey(query: find.query, content: hasher.finalize())
    }

    private func search() async {
        let query = find.query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            find.update(matches: [], for: "")
            return
        }
        do {
            try await Task.sleep(for: .milliseconds(150))
        } catch {
            return
        }
        let matches = await ConversationTextMatch.matchingMessageIDsInBackground(
            in: viewModel.messages,
            query: query
        )
        guard !Task.isCancelled else { return }
        find.update(matches: matches, for: query)
    }
}
