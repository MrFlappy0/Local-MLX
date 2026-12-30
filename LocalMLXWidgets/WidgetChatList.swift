import SwiftUI
import WidgetKit

/// The chats a widget keeps at hand, each one a link.
struct WidgetChatList: View {
    let entry: LocalMLXStatusEntry
    let limit: Int
    var showsDate = false

    var body: some View {
        let chats = entry.chats.prefix(limit)
        if chats.isEmpty {
            VStack(spacing: 4) {
                Image(systemName: "bubble.left.and.bubble.right")
                    .font(showsDate ? .title2 : .body)
                    .accessibilityHidden(true)
                Text(entry.emptyTitle)
                    .font(.caption)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(WidgetInk.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(chats) { chat in
                    row(chat)
                        .frame(maxHeight: showsDate ? 32 : .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    @ViewBuilder
    private func row(_ chat: LocalMLXWidgetConversationSummary) -> some View {
        if let url = LocalMLXDeepLink.conversation(chat.id).url {
            Link(destination: url) {
                HStack(spacing: 8) {
                    Image(systemName: "bubble.left")
                        .foregroundStyle(WidgetInk.secondary)
                        .accessibilityHidden(true)
                    Text(chat.title)
                        .foregroundStyle(WidgetInk.primary)
                        .lineLimit(1)
                        .privacySensitive()
                    Spacer(minLength: 4)
                    if showsDate {
                        Text(chat.updatedAt, format: .relative(presentation: .named, unitsStyle: .abbreviated))
                            .foregroundStyle(WidgetInk.secondary)
                            .lineLimit(1)
                    }
                }
                .font(.caption)
                .frame(maxHeight: .infinity)
            }
        }
    }
}
