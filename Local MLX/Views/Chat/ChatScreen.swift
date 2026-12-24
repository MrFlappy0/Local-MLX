import SwiftUI

/// Layout container for a conversation: the transcript fills the screen and the
/// composer floats over its bottom edge, staying above the keyboard on iOS.
/// An empty conversation can lift the composer to the middle of the screen.
struct ChatScreen<Content: View, Composer: View>: View {
    private let centersComposer: Bool
    private let content: Content
    private let composer: Composer

    @State private var height: CGFloat = 0

    init(
        centersComposer: Bool = false,
        @ViewBuilder content: () -> Content,
        @ViewBuilder composer: () -> Composer
    ) {
        self.centersComposer = centersComposer
        self.content = content()
        self.composer = composer()
    }

    var body: some View {
        // The content can be several views (a banner above the transcript). Without one container,
        // each of them would get its own composer.
        VStack(spacing: 0) { content }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                composer
                    .padding(.bottom, centersComposer ? height * 0.3 : 0)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
    }
}
