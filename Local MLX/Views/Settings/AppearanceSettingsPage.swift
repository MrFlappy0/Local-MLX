import SwiftUI

struct AppearanceSettingsPage: View {
    @AppStorage(LocalMLXPreferenceKeys.appearance) private var appearance = "system"
    @AppStorage(LocalMLXPreferenceKeys.interfaceLanguage) private var interfaceLanguage = "en"
    @State private var isAvatarStudioPresented = false

    var body: some View {
        Form {
            Section {
                SettingsPageHeader(.appearance, detail: "Your companion, the theme and the language.")
            }

            Section("Avatar") {
                Button {
                    isAvatarStudioPresented = true
                } label: {
                    HStack(spacing: 12) {
                        LocalMLXAvatar(size: 44)
                        Text("Customize Avatar…")
                        Spacer()
                        Image(systemName: "chevron.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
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
        .formStyle(.grouped)
        .sheet(isPresented: $isAvatarStudioPresented) { AvatarStudioSheet() }
    }
}
