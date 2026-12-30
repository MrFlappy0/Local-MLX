import SwiftUI

/// One chat in the sidebar: its title, and on the trailing edge at most one of the actions menu,
/// the reply being written or the sync conflict.
struct SidebarChatRow<MenuContent: View>: View {
    let conversation: ConversationSummary
    var snippet: String?
    /// For search results, where pinned chats have no section of their own.
    var showsPin = false
    var isSelected = false
    var isGenerating = false
    var isIndented = false
    let onOpen: () -> Void
    /// The content of both the "…" menu and the context menu.
    @ViewBuilder let menu: () -> MenuContent

    @State private var isHovered = false

    var body: some View {
        Button(action: onOpen) {
            label.padding(.trailing, isHovered ? SidebarRowMenu<MenuContent>.width : 0)
        }
        .buttonStyle(.gaugeRow(isSelected: isSelected))
        .modifier(SidebarRowMenu(isHovered: $isHovered, menu: menu))
        .padding(.leading, isIndented ? 20 : 0)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var label: some View {
        HStack(spacing: LocalMLXTheme.Spacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(conversation.title)
                    .fontWeight(isSelected ? .medium : .regular)
                    .lineLimit(1)
                if let snippet {
                    Text(snippet)
                        .font(LocalMLXTheme.Typography.metadata)
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if showsPin {
                Image(systemName: "pin.fill")
                    .font(LocalMLXTheme.Typography.metadata)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .accessibilityLabel("Pinned")
            }
            if !isHovered {
                indicator
            }
        }
        .padding(.vertical, snippet == nil ? 0 : 6)
    }

    @ViewBuilder
    private var indicator: some View {
        if isGenerating {
            ProgressView()
                .controlSize(.mini)
                .accessibilityLabel("Generating response")
        } else if conversation.syncConflictOriginalID != nil {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(LocalMLXTheme.warningTint)
                .accessibilityLabel("Conflict copy")
        }
    }
}

/// The "…" button shown over a hovered row, with the same content as its context menu.
struct SidebarRowMenu<MenuContent: View>: ViewModifier {
    /// Room the row's label leaves for the button.
    static var width: CGFloat { 28 }

    @Binding var isHovered: Bool
    @ViewBuilder let menu: () -> MenuContent

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .trailing) {
                if isHovered {
                    Menu {
                        menu()
                    } label: {
                        Label("More Actions", systemImage: "ellipsis")
                    }
                    .menuStyle(.button)
                    .buttonStyle(.gaugeIcon)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("More Actions")
                    .padding(.trailing, 2)
                }
            }
            .onHover { isHovered = $0 }
            .contextMenu { menu() }
    }
}

#Preview {
    let plain = ConversationSummary(LocalConversation(title: "Actor isolation in Swift"))
    let conflict = ConversationSummary(
        LocalConversation(title: "Trip planning notes", syncConflictOriginalID: UUID())
    )
    VStack(spacing: 2) {
        SidebarChatRow(conversation: plain, onOpen: {}) { Button("Rename") {} }
        SidebarChatRow(conversation: plain, isSelected: true, onOpen: {}) { Button("Rename") {} }
        SidebarChatRow(conversation: plain, isGenerating: true, onOpen: {}) { Button("Rename") {} }
        SidebarChatRow(conversation: conflict, onOpen: {}) { Button("Rename") {} }
        SidebarChatRow(
            conversation: plain,
            snippet: "An actor serializes access to its state, so two tasks never write it at once.",
            onOpen: {}
        ) { Button("Rename") {} }
        SidebarChatRow(conversation: plain, showsPin: true, onOpen: {}) { Button("Rename") {} }
        SidebarChatRow(conversation: plain, isIndented: true, onOpen: {}) { Button("Rename") {} }
    }
    .frame(width: 252)
    .background(LocalMLXTheme.Surface.sidebar)
}
