import SwiftUI

/// The card that opens a settings page: its coloured tile, its name and what it is for.
struct SettingsPageHeader: View {
    private let destination: SettingsDestination
    private let detail: LocalizedStringKey

    init(_ category: SettingsCategory, detail: LocalizedStringKey) {
        destination = .category(category)
        self.detail = detail
    }

    var body: some View {
        VStack(spacing: 8) {
            SettingsIconTile(destination: destination, scale: 1.9)
                .padding(.bottom, 2)
            Text(destination.title)
                .font(.title3.weight(.semibold))
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Settings Page Header") {
    Form {
        Section {
            SettingsPageHeader(.voice, detail: "Spoken language, reading voice and voice conversations.")
        }
    }
    .formStyle(.grouped)
}
