import SwiftUI

/// The title of a sidebar group, as a list row. It can fold its group and offer to add to it.
struct SidebarSectionHeader: View {
    let title: LocalizedStringKey
    /// Nil gives a plain title.
    var isExpanded: Binding<Bool>?
    var addTitle: LocalizedStringKey?
    var onAdd: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: LocalMLXTheme.Spacing.xs) {
            if let isExpanded {
                foldingTitle(isExpanded)
            } else {
                titleText.accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 0)
            if let addTitle, let onAdd {
                Button(action: onAdd) {
                    Label(addTitle, systemImage: "plus")
                }
                .buttonStyle(.gaugeIcon)
                .help(addTitle)
            }
        }
        .padding(.top, LocalMLXTheme.Spacing.lg)
        .padding(.bottom, LocalMLXTheme.Spacing.xs)
        .padding(.horizontal, LocalMLXTheme.Metrics.rowPadding)
    }

    private var titleText: some View {
        Text(title)
            .font(LocalMLXTheme.Typography.sectionLabel)
            .foregroundStyle(LocalMLXTheme.Ink.secondary)
            .textCase(nil)
    }

    private func foldingTitle(_ isExpanded: Binding<Bool>) -> some View {
        Button {
            withAnimation(LocalMLXTheme.Motion.resolved(LocalMLXTheme.Motion.quick, reduceMotion: reduceMotion)) {
                isExpanded.wrappedValue.toggle()
            }
        } label: {
            HStack(spacing: LocalMLXTheme.Spacing.xs) {
                titleText
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .rotationEffect(.degrees(isExpanded.wrappedValue ? 90 : 0))
                    .accessibilityHidden(true)
            }
            .localMLXTouchTarget()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
        .accessibilityValue(isExpanded.wrappedValue ? Text("Expanded") : Text("Collapsed"))
    }
}

extension View {
    /// A sidebar list row without the system's separator, fill and margins: the row draws its own.
    func sidebarListRow(isCompact: Bool = false) -> some View {
        let side: CGFloat = isCompact ? LocalMLXTheme.Metrics.rowPadding : 0
        return listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 1, leading: side, bottom: 1, trailing: side))
    }
}

#Preview {
    @Previewable @State var isExpanded = true
    VStack(alignment: .leading, spacing: 0) {
        SidebarSectionHeader(title: "Recents")
        SidebarSectionHeader(title: "Pinned", isExpanded: $isExpanded)
        SidebarSectionHeader(title: "Projects", isExpanded: $isExpanded, addTitle: "New Project", onAdd: {})
    }
    .frame(width: 252)
    .background(LocalMLXTheme.Surface.sidebar)
}
