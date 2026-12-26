import SwiftUI
import UniformTypeIdentifiers

/// Picks a recording, transcribes it on this device and hands the text to the composer.
struct AudioTranscriptionSheet: View {
    let onAddToChat: (DocumentAttachment) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var transcription = AudioTranscription()
    @State private var isImporterPresented = false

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
        .task(id: transcription.language) { await transcription.checkDownload() }
        .onDisappear { transcription.cancel() }
        #if os(macOS)
        .frame(minWidth: 480, idealWidth: 560, minHeight: 360, idealHeight: 440)
        #endif
    }

    @ViewBuilder
    private var content: some View {
        switch transcription.phase {
        case .choosing:
            ContentUnavailableView {
                Label("Transcribe a Recording", systemImage: "waveform.badge.magnifyingglass")
            } description: {
                Text("Choose a voice memo or meeting recording. It is turned into text on this device.")
            } actions: {
                chooseButton
                    .buttonStyle(.borderedProminent)
            }
        case .ready:
            VStack(spacing: 16) {
                fileHeader
                languagePicker
                if transcription.needsDownload {
                    Text("Apple will first download its speech model for this language.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                Button(transcription.needsDownload ? "Download and Transcribe" : "Transcribe") {
                    transcription.start()
                }
                .buttonStyle(.borderedProminent)
                chooseButton
            }
        case .working:
            VStack(spacing: 12) {
                fileHeader
                ProgressView(value: transcription.progress)
                    .accessibilityLabel("Transcribing")
                transcript
                Button("Cancel") { transcription.cancel() }
            }
        case .done:
            VStack(spacing: 12) {
                fileHeader
                transcript
                HStack {
                    Button("Copy", systemImage: "doc.on.doc") {
                        LocalMLXClipboard.copy(transcription.text)
                    }
                    chooseButton
                }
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

    private var chooseButton: some View {
        Button("Choose Audio File…") { isImporterPresented = true }
    }

    private var fileHeader: some View {
        VStack(spacing: 4) {
            Text(verbatim: transcription.fileName)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)
            Text("Transcriber: \(transcription.modelName)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var languagePicker: some View {
        Picker("Spoken Language", selection: $transcription.language) {
            ForEach(AudioTranscription.languages, id: \.self) { identifier in
                Text(verbatim: locale.localizedString(forIdentifier: identifier) ?? identifier)
                    .tag(identifier)
            }
        }
        .fixedSize()
    }

    private var transcript: some View {
        ScrollView {
            Text(verbatim: transcription.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .defaultScrollAnchor(transcription.phase == .working ? .bottom : .top)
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
