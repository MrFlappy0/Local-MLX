import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Talk and listen without touching the screen.
struct VoiceConversationView: View {
    @State private var conversation: VoiceConversation
    /// The words recognized so far in the turn being recorded.
    private let liveWords: () -> String
    /// Loudness of the voice being recorded, from 0 to 1.
    private let level: () -> Double

    @AppStorage(SpokenLanguage.preferenceKey) private var spokenLanguage = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    @State private var wasIdleTimerDisabled = false
    #endif

    init(io: VoiceConversationIO, liveWords: @escaping () -> String = { "" }, level: @escaping () -> Double = { 0 }) {
        _conversation = State(initialValue: VoiceConversation(io: io))
        self.liveWords = liveWords
        self.level = level
    }

    var body: some View {
        VStack(spacing: LocalMLXTheme.Spacing.lg) {
            HStack {
                Spacer()
                languageMenu
            }
            portrait
            status
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            transcript
            controls
        }
        .padding(24)
        .tracksPointer()
        .onAppear {
            #if os(iOS)
            // The screen must not lock in the middle of a sentence.
            wasIdleTimerDisabled = UIApplication.shared.isIdleTimerDisabled
            UIApplication.shared.isIdleTimerDisabled = true
            #endif
            conversation.start()
        }
        .onDisappear {
            #if os(iOS)
            UIApplication.shared.isIdleTimerDisabled = wasIdleTimerDisabled
            #endif
            conversation.end()
        }
        // The turn being recorded starts again in the new language.
        .onChange(of: spokenLanguage) { conversation.start() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { dismiss() }
        }
        #if os(macOS)
        .frame(width: 480, height: 540)
        #endif
    }

    private var portrait: some View {
        ZStack {
            Circle()
                .fill(LocalMLXTheme.accent.opacity(0.14))
                .frame(width: 132, height: 132)
                .scaleEffect(haloScale)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: haloScale)
                .accessibilityHidden(true)
            PointerFollowingAvatar(size: 104, mood: mood)
        }
        .frame(height: 176)
    }

    private var transcript: some View {
        ScrollView {
            VStack(spacing: 12) {
                let words = conversation.phase == .listening ? liveWords() : conversation.heard
                if !words.isEmpty {
                    Text(verbatim: words)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(LocalMLXTheme.subtleFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                if conversation.phase != .listening, !conversation.answer.isEmpty {
                    Text(verbatim: ResponseSpeechCoordinator.plainSpeechText(from: conversation.answer))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .textSelection(.enabled)
        }
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .frame(maxHeight: .infinity)
    }

    private var controls: some View {
        HStack(spacing: 28) {
            switch conversation.phase {
            case .speaking:
                roundButton("Interrupt", symbol: "hand.raised.fill") { conversation.interrupt() }
            case .paused:
                roundButton("Resume", symbol: "play.fill") { conversation.start() }
            default:
                EmptyView()
            }
            roundButton("End", symbol: "xmark", tint: .red) { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        .frame(height: 76)
    }

    private func roundButton(
        _ title: LocalizedStringKey,
        symbol: String,
        tint: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(tint == nil ? AnyShapeStyle(.primary) : AnyShapeStyle(.white))
                    .frame(width: 52, height: 52)
                    .background(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(LocalMLXTheme.subtleFill), in: Circle())
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var languageMenu: some View {
        Picker("Spoken Language", selection: $spokenLanguage) {
            Text("Automatic").tag("")
            ForEach(SpokenLanguage.identifiers, id: \.self) { identifier in
                Text(verbatim: locale.localizedString(forIdentifier: identifier) ?? identifier)
                    .tag(identifier)
            }
        }
        .labelsHidden()
        .fixedSize()
    }

    private var mood: AvatarMood {
        switch conversation.phase {
        case .preparing, .thinking: .thinking
        case .speaking: .speaking
        case .listening: .idle
        case .paused, .ended: .sleeping
        }
    }

    /// The halo swells with the voice while listening.
    private var haloScale: Double {
        switch conversation.phase {
        case .listening: 1 + level() * 0.35
        case .speaking: 1.15
        default: 1
        }
    }

    @ViewBuilder
    private var status: some View {
        switch conversation.phase {
        case .preparing: Text("Getting Ready…")
        case .listening: Text("Listening…")
        case .thinking: Text("Thinking…")
        case .speaking: Text("Speaking…")
        case .paused(let reason): Text(verbatim: reason)
        case .ended: Text("Conversation Ended")
        }
    }
}

#Preview {
    VoiceConversationView(io: VoiceConversationIO(
        prepare: {},
        listen: { try await Task.sleep(for: .seconds(3600)); return "" },
        reply: { words, _ in words },
        speak: { _ in },
        silence: {}
    ), liveWords: { "What should I cook tonight?" }, level: { 0.5 })
}
