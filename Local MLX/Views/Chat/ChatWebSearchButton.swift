import SwiftUI

/// Turns web search on for the chat, next to the composer.
struct ChatWebSearchButton: View {
    let viewModel: LocalChatViewModel

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage(WebSearchConfiguration.providerKey) private var provider = WebSearchProvider.duckDuckGo

    var body: some View {
        let isOn = viewModel.isWebSearchEnabled
        Button {
            viewModel.isWebSearchEnabled.toggle()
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
    }
}
