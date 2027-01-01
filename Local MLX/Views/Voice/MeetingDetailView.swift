import SwiftUI

/// One meeting: its notes, its transcript and what can be done with them.
struct MeetingDetailView: View {
    private enum Page: Hashable {
        case notes
        case transcript
    }

    let studio: MeetingStudio
    let meeting: Meeting
    let onTranslate: (String) -> Void
    let onDelete: () -> Void

    @Environment(\.locale) private var locale
    @State private var page = Page.notes
    @State private var isDeletePresented = false

    private var work: MeetingStudio.Work? { studio.work[meeting.id] }

    private var shownText: String {
        page == .notes && !meeting.notes.isEmpty ? meeting.notes : meeting.transcript
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.lg) {
            header
            if let error = studio.errors[meeting.id] {
                LocalMLXInlineNotice(tone: .error, message: error)
            }
            switch work {
            case .transcribing(let progress, let text):
                transcribing(progress: progress, text: text)
            case .writingNotes:
                HStack(spacing: LocalMLXTheme.Spacing.sm) {
                    ProgressView().controlSize(.small)
                    Text("Writing notes")
                    Spacer(minLength: 0)
                    Button("Cancel") { studio.cancel(meeting.id) }
                }
                textCard
            case nil:
                if meeting.transcript.isEmpty {
                    notTranscribed
                } else {
                    finished
                }
            }
        }
        .confirmationDialog("Delete this meeting?", isPresented: $isDeletePresented, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: onDelete)
        } message: {
            Text("The recording, its transcript and its notes are removed from this device. This cannot be undone.")
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: LocalMLXTheme.Spacing.md) {
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.xs) {
                TextField("Meeting Title", text: Binding(
                    get: { meeting.title },
                    set: { title in studio.store.update(meeting.id) { $0.title = title } }
                ), axis: .vertical)
                .textFieldStyle(.plain)
                .font(.title2.weight(.semibold))
                Text(verbatim: [
                    meeting.createdAt.formatted(.dateTime.day().month().year().hour().minute().locale(locale)),
                    Duration.seconds(meeting.duration.rounded()).formatted(.time(pattern: .hourMinuteSecond)),
                    locale.localizedString(forIdentifier: meeting.language) ?? meeting.language
                ].joined(separator: " · "))
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
            }
            Spacer(minLength: 0)
            Menu("Meeting Actions", systemImage: "ellipsis.circle") {
                ShareLink("Share Recording", item: studio.store.audioURL(for: meeting.id))
                if !meeting.transcript.isEmpty {
                    Button("Transcribe Again", systemImage: "arrow.clockwise") { studio.transcribe(meeting.id) }
                        .disabled(work != nil)
                }
                Divider()
                Button("Delete", systemImage: "trash", role: .destructive) { isDeletePresented = true }
            }
            .labelStyle(.iconOnly)
            .menuIndicator(.hidden)
            .fixedSize()
        }
    }

    private func transcribing(progress: Double, text: String) -> some View {
        StudioCard {
            ProgressView(value: progress) {
                Text("Transcribing")
            } currentValueLabel: {
                Text(progress, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
            }
            if !text.isEmpty {
                Text(verbatim: text)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
            }
            Button("Cancel") { studio.cancel(meeting.id) }
        }
    }

    private var notTranscribed: some View {
        ContentUnavailableView {
            Label("Not Transcribed", systemImage: "waveform")
        } description: {
            Text("The recording is saved on this device.")
        } actions: {
            Button("Transcribe") { studio.transcribe(meeting.id) }
                .localMLXProminentButton()
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var finished: some View {
        if !meeting.notes.isEmpty {
            Picker("Shown Text", selection: $page) {
                Text("Notes").tag(Page.notes)
                Text("Transcript").tag(Page.transcript)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        } else if !studio.canWriteNotes {
            LocalMLXInlineNotice(
                tone: .info,
                message: localizedString("Notes need Apple Intelligence, which is not available on this device. The transcript is ready.", locale: locale)
            )
        }
        textCard
        LocalMLXFlowLayout(spacing: LocalMLXTheme.Spacing.sm, lineSpacing: LocalMLXTheme.Spacing.sm) {
            if studio.canWriteNotes, meeting.notes.isEmpty {
                Button("Write Notes", systemImage: "sparkles") { studio.writeNotes(meeting.id) }
                    .localMLXProminentButton()
            }
            ReadAloudButton(text: shownText)
            Button("Translate", systemImage: "translate") { onTranslate(shownText) }
            Button("Copy", systemImage: "doc.on.doc") { LocalMLXClipboard.copy(shownText) }
            ShareLink(item: shownText)
        }
        .buttonStyle(.bordered)
    }

    private var textCard: some View {
        StudioCard {
            if page == .notes, !meeting.notes.isEmpty {
                MarkdownMessageView(text: meeting.notes)
            } else {
                Text(verbatim: meeting.transcript)
            }
        }
        .textSelection(.enabled)
    }
}
