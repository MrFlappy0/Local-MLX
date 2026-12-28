import SwiftUI
import UniformTypeIdentifiers

/// Picks or receives a recording, transcribes it on this device and hands the text to the composer.
struct AudioTranscriptionSheet: View {
    let onAddToChat: (DocumentAttachment) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var transcription = AudioTranscription()
    @State private var isImporterPresented = false
    @State private var isDropTargeted = false

    var body: some View {
        NavigationStack {
            content
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .localizedNavigationTitle("Audio Transcription")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                    }
                    if transcription.phase == .done {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Add to Chat", action: addToChat)
                        }
                    }
                }
        }
        .fileImporter(isPresented: $isImporterPresented, allowedContentTypes: [.audio]) { result in
            switch result {
            case .success(let url): transcription.choose(url)
            case .failure(let error): transcription.report(error)
            }
        }
        // A recording can be dragged in from Finder or Files at any time but during work.
        .dropDestination(for: URL.self) { urls, _ in
            guard transcription.phase != .working, let url = urls.first else { return false }
            return transcription.choose(url)
        } isTargeted: { isDropTargeted = $0 }
        .task(id: transcription.language) { await transcription.checkDownload() }
        .onDisappear { transcription.cancel() }
        #if os(macOS)
        .frame(minWidth: 520, idealWidth: 600, minHeight: 440, idealHeight: 520)
        #endif
    }

    @ViewBuilder
    private var content: some View {
        switch transcription.phase {
        case .choosing:
            dropZone
        case .ready:
            VStack(spacing: 16) {
                fileCard
                options
                if transcription.needsDownload {
                    Label("Apple will first download its speech model for this language.", systemImage: "arrow.down.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                Spacer(minLength: 0)
                Button {
                    transcription.start()
                } label: {
                    Label(transcription.needsDownload ? "Download and Transcribe" : "Transcribe", systemImage: "waveform")
                        .frame(maxWidth: 280)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                chooseButton
                    .buttonStyle(.borderless)
            }
        case .working:
            VStack(spacing: 12) {
                fileCard
                ProgressView(value: transcription.progress) {
                    Text("Transcribing")
                } currentValueLabel: {
                    Text(transcription.progress, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                }
                textArea
                Button("Cancel") { transcription.cancel() }
            }
        case .done:
            VStack(spacing: 12) {
                fileCard
                if !transcription.summary.isEmpty {
                    Picker("Shown Text", selection: $transcription.showsSummary) {
                        Text("Transcript").tag(false)
                        Text("Summary").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                textArea
                if let error = transcription.summaryError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                actionBar
            }
        case .failed(let message):
            ContentUnavailableView {
                Label("Transcription Failed", systemImage: "exclamationmark.triangle")
            } description: {
                Text(verbatim: message)
            } actions: {
                chooseButton
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private var dropZone: some View {
        ContentUnavailableView {
            Label("Transcribe a Recording", systemImage: "waveform.badge.plus")
        } description: {
            Text("Choose a voice memo or meeting recording. It is turned into text on this device.")
        } actions: {
            chooseButton
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            isDropTargeted ? LocalMLXTheme.accent.opacity(0.1) : .clear,
            in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous)
                .strokeBorder(
                    isDropTargeted ? LocalMLXTheme.accent : LocalMLXTheme.outline,
                    style: StrokeStyle(lineWidth: 1.5, dash: [7, 6])
                )
        }
    }

    private var chooseButton: some View {
        Button("Choose Audio File…") { isImporterPresented = true }
    }

    private var fileCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "waveform")
                .font(.title2)
                .foregroundStyle(LocalMLXTheme.accent)
                .frame(width: 44, height: 44)
                .background(LocalMLXTheme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: transcription.fileName)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(verbatim: fileDetails)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(LocalMLXTheme.cardBackground, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous).strokeBorder(LocalMLXTheme.outline) }
    }

    private var fileDetails: String {
        var details: [String] = []
        if let duration = transcription.duration {
            details.append(Duration.seconds(duration.rounded()).formatted(.time(pattern: .minuteSecond)))
        }
        if let byteCount = transcription.byteCount {
            details.append(formattedBytes(byteCount, style: .file))
        }
        return details.joined(separator: " · ")
    }

    private var options: some View {
        VStack(spacing: 10) {
            LabeledContent("Spoken Language") { languagePicker.labelsHidden().fixedSize() }
            Divider()
            LabeledContent("Transcriber") {
                Text(verbatim: transcription.modelName)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(LocalMLXTheme.cardBackground, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous).strokeBorder(LocalMLXTheme.outline) }
    }

    private var languagePicker: some View {
        Picker("Spoken Language", selection: $transcription.language) {
            ForEach(SpokenLanguage.identifiers, id: \.self) { identifier in
                Text(verbatim: locale.localizedString(forIdentifier: identifier) ?? identifier)
                    .tag(identifier)
            }
        }
    }

    private var textArea: some View {
        ScrollView {
            Text(verbatim: transcription.shownText)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
        }
        .defaultScrollAnchor(transcription.phase == .working ? .bottom : .top)
        .background(LocalMLXTheme.subtleFill, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous))
    }

    private var actionBar: some View {
        HStack(spacing: 12) {
            Text("\(transcription.wordCount) words")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Spacer(minLength: 0)
            if transcription.isSummarizing {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Summarizing")
            } else if transcription.canSummarize, transcription.summary.isEmpty {
                Button("Summarize", systemImage: "sparkles") { transcription.summarize() }
            }
            Button("Copy", systemImage: "doc.on.doc") {
                LocalMLXClipboard.copy(transcription.shownText)
            }
            ShareLink(item: transcription.shownText)
            Button("Choose Audio File…", systemImage: "folder") { isImporterPresented = true }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.bordered)
    }

    private func addToChat() {
        do {
            onAddToChat(try transcription.attachment())
            dismiss()
        } catch {
            transcription.report(error)
        }
    }
}

#Preview {
    AudioTranscriptionSheet { _ in }
}
