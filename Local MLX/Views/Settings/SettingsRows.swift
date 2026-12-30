import SwiftUI

/// Keeps settings icons quiet and aligned in one column.
struct SettingsLabelStyle: LabelStyle {
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 20

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: LocalMLXTheme.Spacing.sm) {
            configuration.icon
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .frame(width: iconWidth)
                .accessibilityHidden(true)
            configuration.title
        }
    }
}

extension LabelStyle where Self == SettingsLabelStyle {
    static var settingsRow: SettingsLabelStyle { SettingsLabelStyle() }
}

/// A full-width form row that opens another screen.
struct SettingsNavigationRow: View {
    let title: LocalizedStringKey
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Label(title, systemImage: symbol)
                    .labelStyle(.settingsRow)
                Spacer(minLength: LocalMLXTheme.Spacing.sm)
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(LocalMLXTheme.Ink.tertiary)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
