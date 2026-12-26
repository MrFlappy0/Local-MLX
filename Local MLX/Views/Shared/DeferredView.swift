import SwiftUI

/// Builds its content in its own body, so that what the content reads only redraws this part
/// of the screen and not the whole view that declares it.
struct DeferredView<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
    }
}
