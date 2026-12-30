import SwiftUI

/// The search provider, the user's key or server, and whether the model may search on its own.
struct WebSearchSettingsPage: View {
    @AppStorage(WebSearchConfiguration.providerKey) private var provider = WebSearchProvider.duckDuckGo
    @AppStorage(WebSearchConfiguration.addressKey) private var address = ""
    @AppStorage(WebSearchConfiguration.automaticKey) private var searchesAutomatically = false
    @AppStorage(ContentPolicy.webSearchConsentKey) private var consentedProvider = ""
    @State private var isAskingConsent = false

    var body: some View {
        SettingsForm {
            Section {
                SettingsPageHeader(.webSearch, detail: "Lets the model look things up. Nothing is searched until you turn it on.")
            }

            Section {
                Picker("Search Provider", selection: $provider) {
                    ForEach(WebSearchProvider.allCases) { provider in
                        Text(verbatim: provider.name).tag(provider)
                    }
                }
                if provider == .searxng {
                    TextField("Server Address", text: $address, prompt: Text(verbatim: "https://searx.example.org"))
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        #endif
                    if !address.isEmpty, WebSearchConfiguration.searxngURL(from: address) == nil {
                        Label("Use an HTTPS address. HTTP is only accepted for a server on your network.", systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(LocalMLXTheme.warningTint)
                    }
                }
                if provider.needsKey {
                    // A new identity for each provider, so a typed key never moves to another one.
                    WebSearchKeyField(provider: provider)
                        .id(provider)
                }
            } footer: {
                VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.xs) {
                    explanation
                    Text("For a follow-up question, the loaded model writes the search words on this device. It reads only that message and up to four of your earlier ones, not documents, memories or web pages. The words are shown with the reply.")
                }
            }

            Section {
                Toggle("Let the model decide when to search", isOn: automaticBinding)
            } footer: {
                Text("The model writes the search words itself, and they are shown with its reply. The globe button next to the message field still searches with every message. Private chats only search with the globe, and the built-in Apple model cannot search on its own.")
            }
        }
        .webSearchConsentAlert(isPresented: $isAskingConsent, provider: provider) {
            searchesAutomatically = true
        }
    }

    /// On only once the person agreed to send words to the chosen provider.
    private var automaticBinding: Binding<Bool> {
        Binding(
            get: { searchesAutomatically && consentedProvider == provider.rawValue },
            set: { isOn in
                if isOn, consentedProvider != provider.rawValue {
                    isAskingConsent = true
                } else {
                    searchesAutomatically = isOn
                }
            }
        )
    }

    private var explanation: Text {
        switch provider {
        case .duckDuckGo:
            Text("No account needed. Search words go to DuckDuckGo, or Wikipedia when it does not answer. DuckDuckGo sometimes refuses automated searches.")
        case .searxng:
            Text("Search words go to your SearXNG server. Its JSON format must be enabled in settings.yml.")
        case .brave, .tavily:
            Text("Search words go to \(provider.name) with your key, which stays in this device's keychain. The provider may charge for searches.")
        }
    }
}

private struct WebSearchKeyField: View {
    let provider: WebSearchProvider

    @State private var key = ""
    @State private var savedKey = ""

    var body: some View {
        SecureField("API Key", text: $key)
            .autocorrectionDisabled()
            .onSubmit(save)
            .onAppear {
                savedKey = WebSearchConfiguration.apiKey(for: provider)
                key = savedKey
            }
        HStack {
            if let page = provider.keyPage {
                Link("Get a Key", destination: page)
            }
            Spacer()
            if !savedKey.isEmpty, key == savedKey {
                Label("Saved", systemImage: "checkmark")
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
            } else {
                Button("Save Key", action: save)
                    .disabled(key == savedKey)
            }
        }
        .font(.callout)
    }

    private func save() {
        WebSearchConfiguration.saveAPIKey(key, for: provider)
        savedKey = WebSearchConfiguration.apiKey(for: provider)
        key = savedKey
    }
}
