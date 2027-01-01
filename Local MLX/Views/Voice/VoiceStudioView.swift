import SwiftUI

/// Record a meeting and get notes from it, or translate a text and hear it.
struct VoiceStudioView: View {
    enum Tool: Hashable {
        case meetings
        case translate
    }

    var studio = MeetingStudio.shared
    @State var tool = Tool.meetings
    @State var selectedID: UUID?

    @Environment(\.locale) private var locale

    private var selected: Meeting? {
        studio.store.meetings.first { $0.id == selectedID }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.lg) {
                if let error = studio.store.errorMessage {
                    LocalMLXInlineNotice(tone: .error, message: error, onDismiss: { studio.store.errorMessage = nil })
                }
                if tool == .meetings, let selected {
                    MeetingDetailView(studio: studio, meeting: selected) { text in
                        studio.translation.source = text
                        tool = .translate
                    } onDelete: {
                        selectedID = nil
                        studio.delete(selected.id)
                    }
                    .id(selected.id)
                } else {
                    Picker("Tool", selection: $tool) {
                        Text("Meetings").tag(Tool.meetings)
                        Text("Translate").tag(Tool.translate)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 320)
                    .frame(maxWidth: .infinity)

                    switch tool {
                    case .meetings:
                        MeetingRecorderCard(studio: studio, onStop: { selectedID = $0 })
                        MeetingList(studio: studio, onSelect: { selectedID = $0 })
                    case .translate:
                        TranslationPanel(translation: studio.translation)
                    }
                }
            }
            .padding(.vertical, LocalMLXTheme.Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentMargins(.horizontal, LocalMLXTheme.Spacing.lg, for: .scrollContent)
        .readableScrollWidth()
        .background(LocalMLXTheme.canvasBackground)
        .navigationTitle(localizedString("Voice Studio", locale: locale))
        #if os(iOS)
        .navigationBarTitleDisplayMode(selected == nil || tool != .meetings ? .automatic : .inline)
        #endif
        .toolbar {
            if tool == .meetings, selected != nil {
                ToolbarItem(placement: .navigation) {
                    Button("Meetings", systemImage: "chevron.backward") { selectedID = nil }
                }
            }
        }
    }
}

/// A raised block of the studio.
struct StudioCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(LocalMLXTheme.Spacing.lg)
            .background(
                LocalMLXTheme.cardBackground,
                in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous)
                    .strokeBorder(LocalMLXTheme.outline)
            }
    }
}

/// A picker whose name stays on screen; iOS hides it for menus outside a form.
struct NamedPicker<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let picker: () -> Content

    var body: some View {
        HStack(spacing: LocalMLXTheme.Spacing.sm) {
            Text(title)
                .accessibilityHidden(true)
            picker()
                .labelsHidden()
        }
        .fixedSize()
    }
}

/// Reads a text with the installed voice of its language.
struct ReadAloudButton: View {
    let text: String
    @Environment(\.locale) private var locale
    @State private var id = UUID().uuidString
    private let speech = ResponseSpeechCoordinator.shared

    var body: some View {
        let isSpeaking = speech.activeMessageID == id
        Button(isSpeaking ? "Stop Reading" : "Read Aloud", systemImage: isSpeaking ? "stop.fill" : "speaker.wave.2") {
            speech.toggleSpeaking(id: id, markdownText: text, locale: locale)
        }
        .disabled(MeetingRecorder.shared.isActive || text.isEmpty)
        .onChange(of: text) { speech.stop(id: id) }
        .onDisappear { speech.stop(id: id) }
    }
}
