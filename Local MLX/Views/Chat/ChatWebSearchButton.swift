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
        Button {
            // The first search with a provider needs a clear agreement to send it the message.
            if !isOn, consentedProvider != provider.rawValue {
                isAskingConsent = true
            } else {
                viewModel.isWebSearchEnabled.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe")
                // Icon only on iPhone: the composer row has no room for the word.
                if isOn, horizontalSizeClass != .compact {
                    Text(verbatim: "Web")
                }
            }
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(isOn ? LocalMLXTheme.accent : .secondary)
            .padding(.horizontal, 8)
            .frame(minWidth: 34, minHeight: 34)
            .background(isOn ? LocalMLXTheme.accentWash : .clear, in: Capsule())
            .contentShape(Capsule())
            .localMLXTouchTarget()
        }
        .buttonStyle(.plain)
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
