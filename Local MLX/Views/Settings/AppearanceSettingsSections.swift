import SwiftUI

/// The companion, the theme and the interface language. Shown at the top of General.
struct AppearanceSettingsSections: View {
    @AppStorage(LocalMLXPreferenceKeys.appearance) private var appearance = "system"
    @AppStorage(LocalMLXPreferenceKeys.interfaceLanguage) private var interfaceLanguage = "en"
    @AppStorage(AgentProfile.storageKey) private var profileData: Data?
    @State private var isAvatarStudioPresented = false
    @State private var isProfilePresented = false

    var body: some View {
        Group {
            Section("Assistant") {
                row("Customize Avatar…") {
                    isAvatarStudioPresented = true
                } icon: {
                    LocalMLXAvatar(size: 44)
                }
                .sheet(isPresented: $isAvatarStudioPresented) { AvatarStudioSheet() }

                row("Assistant Profile…", detail: AgentProfile(data: profileData).name) {
                    isProfilePresented = true
                } icon: {
                    Image(systemName: "person.text.rectangle")
                        .font(.title2)
                        .foregroundStyle(LocalMLXTheme.Ink.tertiary)
                        .frame(width: 44)
                }
                .sheet(isPresented: $isProfilePresented) { AgentProfileSheet() }
            }

            Section("Appearance & Language") {
                Picker(selection: $appearance) {
                    Text("System").tag("system")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                } label: {
                    Label("Appearance", systemImage: "circle.lefthalf.filled")
                        .labelStyle(.settingsRow)
                }
                .pickerStyle(.segmented)

                Picker(selection: $interfaceLanguage) {
                    Text("English").tag("en")
                    Text("Français").tag("fr")
                    Text(verbatim: "中文（简体）").tag("zh-Hans")
                    Text(verbatim: "Español").tag("es")
                    Text(verbatim: "हिन्दी").tag("hi")
                    Text(verbatim: "العربية").tag("ar")
                    Text(verbatim: "Português (Brasil)").tag("pt-BR")
                    Text(verbatim: "Русский").tag("ru")
                    Text("System language").tag("system")
                } label: {
                    Label("Interface language", systemImage: "globe")
                        .labelStyle(.settingsRow)
                }
            }
        }
    }

    private func row(
        _ title: LocalizedStringKey,
        detail: String = "",
        action: @escaping () -> Void,
        @ViewBuilder icon: () -> some View
    ) -> some View {
        Button(action: action) {
            HStack(spacing: LocalMLXTheme.Spacing.md) {
                icon().accessibilityHidden(true)
                Text(title)
                Spacer()
                Text(verbatim: detail)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(LocalMLXTheme.Ink.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
