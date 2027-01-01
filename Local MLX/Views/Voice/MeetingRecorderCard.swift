import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Starts, shows and stops the recording. Asks for everyone's agreement first.
struct MeetingRecorderCard: View {
    let studio: MeetingStudio
    let onStop: (UUID) -> Void

    @Environment(\.locale) private var locale
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var language = SpokenLanguage.closest(to: SpokenLanguage.current)
    @State private var isConsentPresented = false

    private var recorder: MeetingRecorder { studio.recorder }

    var body: some View {
        if let error = studio.recordingError {
            LocalMLXInlineNotice(
                tone: .error,
                message: error.localizedDescription,
                actionTitle: error == .microphoneDenied ? "Open Settings" : nil,
                onAction: openMicrophoneSettings
            )
        }
        StudioCard {
            if recorder.isActive {
                recording
            } else {
                idle
            }
        }
        .confirmationDialog("Does everyone agree to be recorded?", isPresented: $isConsentPresented, titleVisibility: .visible) {
            Button("Everyone Agrees, Start Recording") { start() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Tell the people in the meeting before you record. In many places recording without their agreement is against the law.")
        }
    }

    @ViewBuilder
    private var idle: some View {
        Text("Record a meeting, then get the transcript and clean notes. Everything stays on this device.")
            .font(.subheadline)
            .foregroundStyle(LocalMLXTheme.Ink.secondary)
            .fixedSize(horizontal: false, vertical: true)
        ViewThatFits(in: .horizontal) {
            HStack {
                languagePicker
                Spacer(minLength: LocalMLXTheme.Spacing.md)
                recordButton
            }
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
                languagePicker
                recordButton
            }
        }
    }

    private var languagePicker: some View {
        NamedPicker(title: "Spoken Language") {
            Picker("Spoken Language", selection: $language) {
                ForEach(SpokenLanguage.identifiers, id: \.self) { identifier in
                    Text(verbatim: locale.localizedString(forIdentifier: identifier) ?? identifier)
                        .tag(identifier)
                }
            }
        }
    }

    private var recordButton: some View {
        Button("Record Meeting", systemImage: "record.circle") { isConsentPresented = true }
            .localMLXProminentButton()
            .controlSize(.large)
    }

    @ViewBuilder
    private var recording: some View {
        VStack(spacing: LocalMLXTheme.Spacing.md) {
            Label(statusTitle, systemImage: recorder.state == .recording ? "record.circle.fill" : "pause.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(recorder.state == .recording ? LocalMLXTheme.dangerTint : LocalMLXTheme.warningTint)
            Text(Duration.seconds(recorder.elapsed.rounded(.down)).formatted(.time(pattern: .hourMinuteSecond)))
                .font(.system(.largeTitle, design: .monospaced).weight(.medium))
                .monospacedDigit()
                .accessibilityLabel("Recording length")
                .accessibilityValue(Duration.seconds(recorder.elapsed.rounded(.down)).formatted(.units(allowed: [.hours, .minutes, .seconds])))
            LevelMeter(levels: recorder.levels, isLive: recorder.state == .recording && !reduceMotion)
            HStack(spacing: LocalMLXTheme.Spacing.md) {
                Button(
                    recorder.state == .recording ? "Pause" : "Resume",
                    systemImage: recorder.state == .recording ? "pause.fill" : "play.fill"
                ) {
                    recorder.state == .recording ? recorder.pause() : recorder.resume()
                }
                .buttonStyle(.bordered)
                Button("Stop and Transcribe", systemImage: "stop.fill") {
                    if let id = studio.stopRecording() { onStop(id) }
                }
                .localMLXProminentButton()
            }
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity)
    }

    private var statusTitle: LocalizedStringKey {
        switch recorder.state {
        case .recording: "Recording"
        case .interrupted: "Interrupted, will resume"
        default: "Paused"
        }
    }

    private func start() {
        let date = Date.now.formatted(.dateTime.day().month().hour().minute().locale(locale))
        let title = localizedString("Meeting, \(date)", locale: locale)
        Task { await studio.startRecording(title: title, language: language) }
    }

    private func openMicrophoneSettings() {
        #if os(iOS)
        let address = UIApplication.openSettingsURLString
        #else
        let address = "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
        #endif
        if let url = URL(string: address) { openURL(url) }
    }
}

/// The loudness of the last few seconds, so a dead microphone shows right away.
struct LevelMeter: View {
    let levels: [Double]
    let isLive: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var height: CGFloat = 40

    var body: some View {
        let padded = Array(repeating: 0, count: max(MeetingRecorder.levelCount - levels.count, 0)) + levels
        HStack(alignment: .center, spacing: 3) {
            ForEach(padded.indices, id: \.self) { index in
                Capsule()
                    .fill(isLive ? LocalMLXTheme.accent : LocalMLXTheme.GaugeColor.outline)
                    .frame(maxWidth: 4)
                    .frame(height: max(3, height * padded[index]))
            }
        }
        .frame(maxWidth: 360)
        .frame(height: height)
        .accessibilityHidden(true)
    }
}
