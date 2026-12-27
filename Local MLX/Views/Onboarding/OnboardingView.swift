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
        .background {
            OnboardingBackdrop(style: AvatarStyle(data: avatarData), energy: Double(step.rawValue) / 4)
        }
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
                .buttonStyle(.borderedProminent)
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

/// A slow wash of the avatar's colours that grows brighter as the introduction advances.
private struct OnboardingBackdrop: View {
    let style: AvatarStyle
    let energy: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: reduceMotion)) { context in
            let time = reduceMotion ? 0 : Float(context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1_000))
            MeshGradient(
                width: 3,
                height: 3,
                points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.5], [0.5 + 0.2 * sin(time * 0.6), 0.45 + 0.16 * cos(time * 0.5)], [1, 0.5],
                    [0, 1], [0.5, 1], [1, 1]
                ],
                colors: [
                    .clear, style.top.color.opacity(0.55), .clear,
                    style.bottom.color.opacity(0.35), style.top.color, style.glow.color.opacity(0.35),
                    .clear, style.bottom.color.opacity(0.55), .clear
                ]
            )
        }
        .opacity(0.16 + 0.2 * energy)
        .background(LocalMLXTheme.canvasBackground)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

#Preview("Introduction") {
    OnboardingView(onFinish: { _ in })
}
