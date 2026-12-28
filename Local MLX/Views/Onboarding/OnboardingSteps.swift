import SwiftUI

/// Title and line of explanation shared by the steps.
struct OnboardingHeading: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey

    var body: some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.title.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(.body)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct OnboardingWakeStep: View {
    let mood: AvatarMood

    var body: some View {
        PointerFollowingAvatar(size: 200, mood: mood)
            .padding(.top, 36)
        if mood != .sleeping {
            OnboardingHeading(
                title: "Hello! I live on your device.",
                subtitle: "Your conversations and documents stay here. Touch the screen or move the pointer: I'm watching."
            )
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
    }
}

struct OnboardingAvatarStep: View {
    @Binding var style: AvatarStyle

    var body: some View {
        PointerFollowingAvatar(size: 130)
        OnboardingHeading(title: "Make me yours", subtitle: "You can change all of this later in Settings.")
        AvatarStudio(style: $style)
    }
}

struct OnboardingGoalStep: View {
    @Binding var goal: OnboardingGoal
    let style: AvatarStyle

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PointerFollowingAvatar(size: 130, mood: goal == .images ? .thinking : .idle, style: costume)
        OnboardingHeading(title: "What shall we do first?", subtitle: "I'll suggest a model that suits this device.")
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(OnboardingGoal.allCases) { item in
                card(item)
            }
        }
        if let model = goal.recommendation() {
            HStack(spacing: 12) {
                ModelFamilyIcon(repositoryID: model.id, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: model.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("About \(model.approximateGigabytes, format: .number.precision(.fractionLength(0...1))) GB")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
            .accessibilityElement(children: .combine)
        }
    }

    /// The avatar dresses for the job while the person looks at the choices.
    private var costume: AvatarStyle {
        var look = style
        switch goal {
        case .chat: look.mouth = .smile
        case .code: look.accessory = .headphones
        case .documents: look.accessory = .glasses
        case .images: look.eyes = .round
        }
        return look
    }

    private func card(_ item: OnboardingGoal) -> some View {
        let isSelected = goal == item
        return Button {
            #if os(iOS)
            IOSHaptics.impactLight()
            #endif
            withAnimation(reduceMotion ? nil : .bouncy) { goal = item }
        } label: {
            VStack(spacing: 10) {
                Image(systemName: item.symbol)
                    .font(.title)
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .symbolEffect(.bounce, value: isSelected && !reduceMotion)
                    .accessibilityHidden(true)
                title(of: item)
                    .font(.headline)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 108)
            .padding(8)
            .background(
                isSelected ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.08),
                in: .rect(cornerRadius: LocalMLXTheme.Radius.card)
            )
            .overlay {
                RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card)
                    .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2)
            }
            .scaleEffect(isSelected && !reduceMotion ? 1.03 : 1)
            .contentShape(.rect(cornerRadius: LocalMLXTheme.Radius.card))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func title(of item: OnboardingGoal) -> Text {
        switch item {
        case .chat: Text("Chat")
        case .code: Text("Code")
        case .documents: Text("Documents")
        case .images: Text("Images")
        }
    }
}

struct OnboardingPreferencesStep: View {
    #if os(iOS)
    @AppStorage(LocalMLXPreferenceKeys.hapticsEnabled) private var hapticsEnabled = true
    #endif
    @State private var states: [AppPermission: AppPermissionState] = [:]

    var body: some View {
        PointerFollowingAvatar(size: 100)
        OnboardingHeading(
            title: "Your choices",
            subtitle: "Nothing is allowed until you switch it on. What I read stays on this device."
        )
        VStack(spacing: 0) {
            #if os(iOS)
            Toggle(isOn: $hapticsEnabled) {
                label("Vibrations", "A light tap when a reply starts and ends.", "iphone.radiowaves.left.and.right")
            }
            .tint(LocalMLXTheme.accent)
            .padding(.vertical, 10)
            Divider()
            #endif
            ForEach(AppPermission.allCases) { permission in
                row(permission)
                if permission != AppPermission.allCases.last { Divider() }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
        Text("To bring in a note, use Share in the Notes app and choose Local MLX.")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .task { refresh() }
    }

    private func row(_ permission: AppPermission) -> some View {
        let state = states[permission] ?? .notDetermined
        return Toggle(isOn: Binding(
            get: { state == .granted },
            set: { isOn in
                guard isOn else { return }
                Task { states[permission] = await AppPermissions.request(permission) }
            }
        )) {
            switch permission {
            case .microphone:
                label("Microphone", detail(state, "To talk with me and dictate messages."), "mic.fill")
            case .speech:
                label("Speech Recognition", detail(state, "To turn your voice into text, on this device."), "waveform")
            case .calendar:
                label("Calendar", detail(state, "To answer questions about your schedule."), "calendar")
            case .reminders:
                label("Reminders", detail(state, "To list reminders and add the ones you confirm."), "checklist")
            }
        }
        // A permission given or refused is changed in the system's own settings.
        .disabled(state != .notDetermined)
        .padding(.vertical, 10)
    }

    private func detail(_ state: AppPermissionState, _ purpose: LocalizedStringKey) -> LocalizedStringKey {
        switch state {
        case .notDetermined: purpose
        case .granted: "Allowed. You can change this in your device's settings."
        case .denied: "Turned off in your device's settings."
        }
    }

    private func label(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, _ symbol: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } icon: {
            Image(systemName: symbol).foregroundStyle(Color.accentColor)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func refresh() {
        for permission in AppPermission.allCases {
            states[permission] = AppPermissions.state(of: permission)
        }
    }
}
