import SwiftUI

/// Turns web search on for the chat, next to the composer.
struct ChatWebSearchButton: View {
    let viewModel: LocalChatViewModel

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage(WebSearchConfiguration.providerKey) private var provider = WebSearchProvider.duckDuckGo
    @AppStorage(ContentPolicy.webSearchConsentKey) private var consentedProvider = ""
    @State private var isAskingConsent = false

    var body: some View {
        let isOn = viewModel.isWebSearchEnabled
        // Icon only on iPhone: the composer row has no room for the word.
        let showsWord = isOn && horizontalSizeClass != .compact
        HStack(spacing: 0) {
            if showsWord {
                Button(action: toggle) {
                    Label {
                        Text(verbatim: "Web")
                    } icon: {
                        Image(systemName: "globe")
                    }
                    .lineLimit(1)
                }
                .buttonStyle(.gaugeChip(isActive: true))
            } else {
                Button(action: toggle) {
                    Label("Web Search", systemImage: "globe")
                        .font(.body.weight(.medium))
                }
                .buttonStyle(.gaugeIcon(isActive: isOn))
            }
        }
        .fixedSize()
        .help("Search the web before answering. Your message is sent to \(provider.recipient).")
        .accessibilityLabel("Web Search")
        .accessibilityValue(isOn ? Text("On") : Text("Off"))
        .webSearchConsentAlert(isPresented: $isAskingConsent, provider: provider) {
            viewModel.isWebSearchEnabled = true
        }
        // Another provider needs its own agreement.
        .onChange(of: provider) {
            if consentedProvider != provider.rawValue { viewModel.isWebSearchEnabled = false }
        }
    }

    private func toggle() {
        // The first search with a provider needs a clear agreement to send it the message.
        if !viewModel.isWebSearchEnabled, consentedProvider != provider.rawValue {
            isAskingConsent = true
        } else {
            viewModel.isWebSearchEnabled.toggle()
        }
    }
}

extension View {
    /// Says who receives the words searched for, and records the agreement before `onAllow`.
    func webSearchConsentAlert(
        isPresented: Binding<Bool>,
        provider: WebSearchProvider,
        onAllow: @escaping () -> Void
    ) -> some View {
        alert("Search the web?", isPresented: isPresented) {
            Button("Allow") {
                UserDefaults.standard.set(provider.rawValue, forKey: ContentPolicy.webSearchConsentKey)
                onAllow()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("While web search is on, your messages, or words taken from them, are sent to \(provider.recipient). The pages found are read on this device.")
        }
    }
}
