import SwiftUI

struct PrivacySettingsPage: View {
    @AppStorage(SpotlightIndexer.enabledKey) private var spotlightEnabled = false

    var body: some View {
        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return Form {
            Section("Privacy & Security Guarantees") {
                Label {
                    Text("Inference, document extraction, OCR, and BM25/NaturalLanguage retrieval run locally on Apple Silicon. Hugging Face is contacted only when browsing or downloading models. The optional Local API binds strictly to 127.0.0.1 with a bearer token.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "lock.shield")
                }
                .labelStyle(.settingsRow)

                Label {
                    Text("Web search is off until you turn it on. Search words then go to the provider chosen in the Web Search settings, and this device downloads the pages it reads.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "globe")
                }
                .labelStyle(.settingsRow)
            }

            Section {
                Toggle("Find chats in Spotlight", isOn: $spotlightEnabled)
            } footer: {
                Text("Only chat titles are indexed, on this device. Messages are never indexed.")
            }

            #if os(macOS)
            Section("Keyboard Shortcuts") {
                LabeledContent("New Conversation", value: "⌘N")
                LabeledContent("Command Palette", value: "⌘K")
                LabeledContent("Focus Composer", value: "⌘L")
                LabeledContent("Toggle Inspector", value: "⌘I")
                LabeledContent("Stop Generation", value: "⌘.")
            }
            #endif

            Section("About Local MLX") {
                LabeledContent("Version", value: "\(appVersion) (\(buildNumber))")
                LabeledContent("License", value: "MIT · Théo Noël (@MrFlappy0)")
                if let repoURL = URL(string: "https://github.com/MrFlappy0/Local-MLX") {
                    Link(destination: repoURL) {
                        Label("View Source on GitHub", systemImage: "arrow.up.right.square")
                            .labelStyle(.settingsRow)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}
