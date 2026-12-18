import SwiftUI

/// Layout container for a conversation: the transcript fills the screen and the
/// composer floats over its bottom edge, staying above the keyboard on iOS.
struct ChatScreen<Content: View, Composer: View>: View {
    private let content: Content
    private let composer: Composer

    init(@ViewBuilder content: () -> Content, @ViewBuilder composer: () -> Composer) {
        self.content = content()
        self.composer = composer()
    }

    var body: some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                composer
            }
    }
}
