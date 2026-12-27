import SwiftUI

/// Keeps the rows of a scrolling page in a readable column while the scroll view itself fills the
/// screen, so the toolbar's edge effect and the scroll bar span the whole width.
private struct ReadableScrollWidth: ViewModifier {
    let width: CGFloat
    @State private var margin: CGFloat = 0

    func body(content: Content) -> some View {
        content
            // nil keeps the platform's own inset: zero would stretch grouped cards to the screen edges.
            .contentMargins(.horizontal, margin > 0 ? margin : nil, for: .scrollContent)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGFloat.self) { max(($0.size.width - width) / 2, 0) } action: {
                margin = $0
            }
    }
}

extension View {
    func readableScrollWidth(_ width: CGFloat = LocalMLXTheme.contentWidth) -> some View {
        modifier(ReadableScrollWidth(width: width))
    }
}
