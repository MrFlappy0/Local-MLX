import SwiftUI

/// The avatar, a short explanation and the next actions, without a surrounding card.
struct LocalMLXEmptyState<Actions: View>: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    var mood: AvatarMood = .idle
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: LocalMLXTheme.Spacing.lg) {
            LocalMLXAvatar(size: 88, mood: mood)

            VStack(spacing: LocalMLXTheme.Spacing.sm) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { actions }
                VStack(spacing: 10) { actions }
            }
            #if os(iOS)
            .controlSize(.large)
            #endif
        }
        .padding(LocalMLXTheme.Spacing.xl)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
    }
}

extension LocalMLXEmptyState where Actions == EmptyView {
    init(title: LocalizedStringKey, message: LocalizedStringKey, mood: AvatarMood = .idle) {
        self.init(title: title, message: message, mood: mood) { EmptyView() }
    }
}
