import SwiftUI

/// Past meetings, newest first.
struct MeetingList: View {
    let studio: MeetingStudio
    let onSelect: (UUID) -> Void

    @Environment(\.locale) private var locale
    @State private var meetingToDelete: Meeting?

    private var meetings: [Meeting] {
        studio.store.meetings.filter { $0.id != studio.recordingID }
    }

    var body: some View {
        if meetings.isEmpty {
            ContentUnavailableView(
                "No Meetings Yet",
                systemImage: "waveform",
                description: Text("Your recordings and their notes appear here.")
            )
            .frame(maxWidth: .infinity)
            .padding(.top, LocalMLXTheme.Spacing.xl)
        } else {
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
                Text("Past Meetings")
                    .font(LocalMLXTheme.Typography.sectionLabel)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .accessibilityAddTraits(.isHeader)
                StudioCard {
                    ForEach(meetings) { meeting in
                        if meeting.id != meetings.first?.id { Divider() }
                        row(meeting)
                    }
                }
            }
            .confirmationDialog(
                "Delete this meeting?",
                isPresented: Binding(get: { meetingToDelete != nil }, set: { if !$0 { meetingToDelete = nil } }),
                titleVisibility: .visible,
                presenting: meetingToDelete
            ) { meeting in
                Button("Delete", role: .destructive) { studio.delete(meeting.id) }
            } message: { _ in
                Text("The recording, its transcript and its notes are removed from this device. This cannot be undone.")
            }
        }
    }

    private func row(_ meeting: Meeting) -> some View {
        Button {
            onSelect(meeting.id)
        } label: {
            HStack(spacing: LocalMLXTheme.Spacing.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: meeting.title)
                        .foregroundStyle(LocalMLXTheme.Ink.primary)
                        .multilineTextAlignment(.leading)
                    Text(verbatim: details(of: meeting))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.caption)
                    .foregroundStyle(LocalMLXTheme.Ink.tertiary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: LocalMLXTheme.Metrics.rowHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Delete", systemImage: "trash", role: .destructive) { meetingToDelete = meeting }
        }
        .accessibilityAction(named: "Delete") { meetingToDelete = meeting }
    }

    private func details(of meeting: Meeting) -> String {
        let status: String = switch studio.work[meeting.id] {
        case .transcribing(let progress, _):
            localizedString("Transcribing \(progress.formatted(.percent.precision(.fractionLength(0))))", locale: locale)
        case .writingNotes:
            localizedString("Writing notes", locale: locale)
        case nil where !meeting.notes.isEmpty:
            localizedString("Notes ready", locale: locale)
        case nil where !meeting.transcript.isEmpty:
            localizedString("Transcript ready", locale: locale)
        case nil:
            localizedString("Not transcribed", locale: locale)
        }
        return [
            meeting.createdAt.formatted(.dateTime.day().month().year().locale(locale)),
            Duration.seconds(meeting.duration.rounded()).formatted(.time(pattern: .hourMinuteSecond)),
            status
        ].joined(separator: " · ")
    }
}
