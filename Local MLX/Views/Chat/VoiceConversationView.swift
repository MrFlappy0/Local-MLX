import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Talk and listen without touching the screen.
struct VoiceConversationView: View {
    @State private var conversation: VoiceConversation
    /// The words recognized so far in the turn being recorded.
    private let liveWords: () -> String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    @State private var wasIdleTimerDisabled = false
    #endif

    init(io: VoiceConversationIO, liveWords: @escaping () -> String = { "" }) {
        _conversation = State(initialValue: VoiceConversation(io: io))
        self.liveWords = liveWords
    }

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: symbol)
                .font(.system(size: 64))
                .foregroundStyle(LocalMLXTheme.accent)
                .symbolEffect(.variableColor.iterative, isActive: isAnimating)
                .contentTransition(.symbolEffect(.replace))
                .frame(height: 88)
                .accessibilityHidden(true)

            status
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)

            ScrollView {
                VStack(spacing: 12) {
                    Text(verbatim: conversation.phase == .listening ? liveWords() : conversation.heard)
                        .foregroundStyle(.secondary)
                    if conversation.phase != .listening {
                        Text(verbatim: ResponseSpeechCoordinator.plainSpeechText(from: conversation.answer))
                    }
                }
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity)
            }

            HStack(spacing: 12) {
                switch conversation.phase {
                case .speaking:
                    Button("Interrupt", systemImage: "hand.raised") { conversation.interrupt() }
                        .buttonStyle(.bordered)
                case .paused:
                    Button("Resume", systemImage: "play.fill") { conversation.start() }
                        .buttonStyle(.bordered)
                default:
                    EmptyView()
                }
                Button("End", systemImage: "xmark") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .keyboardShortcut(.cancelAction)
            }
            .controlSize(.large)
        }
        .padding(28)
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
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { dismiss() }
        }
        #if os(macOS)
        .frame(width: 460, height: 440)
        #endif
    }

    private var symbol: String {
        switch conversation.phase {
        case .preparing: "hourglass"
        case .listening: "waveform"
        case .thinking: "ellipsis"
        case .speaking: "speaker.wave.3"
        case .paused: "pause.circle"
        case .ended: "checkmark.circle"
        }
    }

    private var isAnimating: Bool {
        !reduceMotion && [.listening, .thinking, .speaking].contains(conversation.phase)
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
        reply: { $0 },
        speak: { _ in },
        silence: {}
    ), liveWords: { "What should I cook tonight?" })
}
