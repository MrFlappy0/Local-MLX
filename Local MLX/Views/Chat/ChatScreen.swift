import SwiftUI

/// Layout container for a conversation: the transcript fills the screen and the
/// composer floats over its bottom edge, staying above the keyboard on iOS.
/// An empty conversation can lift the composer to the middle of the screen.
struct ChatScreen<Content: View, Composer: View>: View {
    private let centersComposer: Bool
    private let content: Content
    private let composer: Composer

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
        // The height is read during layout: measuring it afterwards would draw one frame with the
        // composer at the bottom and then make the whole screen jump.
        GeometryReader { proxy in
            VStack(spacing: 0) { content }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    composer
                        .padding(.bottom, centersComposer ? proxy.size.height * 0.28 : 0)
                }
        }
    }
}
