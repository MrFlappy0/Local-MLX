import SwiftUI

/// The heading that opens a settings page: its symbol, its name and what it is for.
struct SettingsPageHeader: View {
    private let destination: SettingsDestination
    private let detail: LocalizedStringKey

    init(_ category: SettingsCategory, detail: LocalizedStringKey) {
        destination = .category(category)
        self.detail = detail
    }

    var body: some View {
        VStack(spacing: LocalMLXTheme.Spacing.sm) {
            SettingsIconTile(destination: destination, scale: 1.9)
                .padding(.bottom, 2)
            Text(destination.title)
                .font(.title3.weight(.semibold))
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, LocalMLXTheme.Spacing.sm)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Settings Page Header") {
    SettingsForm {
        Section {
            SettingsPageHeader(.voice, detail: "Spoken language, reading voice and voice conversations.")
        }
    }
}
