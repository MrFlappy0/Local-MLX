import SwiftUI

struct AppearanceSettingsPage: View {
    @AppStorage("localMLX.appearance") private var appearance = "system"
    @AppStorage("localMLX.interfaceLanguage") private var interfaceLanguage = "en"

    var body: some View {
        Form {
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
                    Text("System language").tag("system")
                } label: {
                    Label("Interface language", systemImage: "globe")
                        .labelStyle(.settingsRow)
                }
            }
        }
        .formStyle(.grouped)
    }
}
