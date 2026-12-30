import SwiftUI

/// The first-run introduction: the avatar wakes up, gets dressed, learns what the person wants to
/// do, and charges as the first model arrives.
struct OnboardingView: View {
    /// Both are nil in previews, which must not touch the network or the model library.
    var downloads: ModelCenterViewModel?
    var library: LocalModelLibrary?
    let onFinish: (OnboardingOutcome) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage(AvatarStyle.storageKey, store: AvatarStyle.defaults) private var avatarData: Data?
    @State private var step = OnboardingStep.wake
    @State private var goal = OnboardingGoal.chat
    @State private var mood = AvatarMood.sleeping

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(spacing: 20) {
                    content
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
            footer
        }
        .background(LocalMLXTheme.canvasBackground.ignoresSafeArea())
        .followsTouch()
        .tracksPointer()
        #if os(macOS)
        .frame(minWidth: 680, idealWidth: 720, maxWidth: 820, minHeight: 600, idealHeight: 660)
        #endif
        .task {
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation(reduceMotion ? nil : .bouncy(duration: 0.6)) { mood = .idle }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .wake:
            OnboardingWakeStep(mood: mood)
        case .avatar:
            OnboardingAvatarStep(style: Binding(
                get: { AvatarStyle(data: avatarData) },
                set: { avatarData = $0.data }
            ))
        case .goal:
            OnboardingGoalStep(goal: $goal, style: AvatarStyle(data: avatarData))
        case .preferences:
            OnboardingPreferencesStep()
        case .model:
            OnboardingModelStep(goal: goal, downloads: downloads, library: library, onFinish: onFinish)
        }
    }

    private var topBar: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(OnboardingStep.allCases, id: \.self) { item in
                    Capsule()
                        .fill(item.rawValue <= step.rawValue ? Color.accentColor : Color.secondary.opacity(0.25))
                        .frame(width: item == step ? 22 : 7, height: 7)
                }
            }
            .animation(reduceMotion ? nil : .bouncy, value: step)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(step.rawValue + 1) of \(OnboardingStep.allCases.count)")
            Spacer()
            Button("Skip") { onFinish(.skipped) }
                .buttonStyle(.borderless)
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
    }

    private var footer: some View {
        // Side by side, very large labels break in the middle of a word.
        let layout = dynamicTypeSize.isAccessibilitySize && step.next != nil
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            // Stacked, the way forward comes first.
            if !dynamicTypeSize.isAccessibilitySize || step.next == nil {
                backButton
            }
            if let next = step.next {
                Button {
                    move(to: next)
                } label: {
                    Text(step == .wake ? "Meet your companion" : "Continue")
                        .frame(maxWidth: .infinity)
                }
                .localMLXProminentButton()
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("onboarding.next")
                if dynamicTypeSize.isAccessibilitySize {
                    backButton
                }
            } else {
                Spacer()
            }
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        // The buttons stay on screen: past this size they would leave the page no room.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    @ViewBuilder
    private var backButton: some View {
        if let previous = step.previous {
            Button("Back") { move(to: previous) }
                .buttonStyle(.bordered)
                .controlSize(.large)
        }
    }

    private func move(to next: OnboardingStep) {
        #if os(iOS)
        IOSHaptics.impactLight()
        #endif
        withAnimation(reduceMotion ? nil : .smooth) { step = next }
    }
}

#Preview("Introduction") {
    OnboardingView(onFinish: { _ in })
}
