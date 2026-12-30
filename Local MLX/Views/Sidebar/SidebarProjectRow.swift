import SwiftUI

/// A project that opens on its own chats.
struct SidebarProjectRow<MenuContent: View>: View {
    let name: String
    let isExpanded: Bool
    let onToggle: () -> Void
    /// The content of both the "…" menu and the context menu.
    @ViewBuilder let menu: () -> MenuContent

    @State private var isHovered = false

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: LocalMLXTheme.Spacing.xs) {
                Label(name, systemImage: "square.stack")
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .accessibilityHidden(true)
            }
            .padding(.trailing, isHovered ? SidebarRowMenu<MenuContent>.width : 0)
        }
        .buttonStyle(.gaugeRow())
        .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))
        .modifier(SidebarRowMenu(isHovered: $isHovered, menu: menu))
    }
}

#Preview {
    VStack(spacing: 2) {
        SidebarProjectRow(name: "Local MLX", isExpanded: false, onToggle: {}) { Button("Project Settings") {} }
        SidebarProjectRow(name: "Coursework", isExpanded: true, onToggle: {}) { Button("Project Settings") {} }
    }
    .frame(width: 252)
    .background(LocalMLXTheme.Surface.sidebar)
}
