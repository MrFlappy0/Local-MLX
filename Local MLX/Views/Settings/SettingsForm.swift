import SwiftUI

/// The frame of every settings page: grouped cards raised over the grouped background.
struct SettingsForm<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        Form {
            Group { content }
                .listRowBackground(LocalMLXTheme.Surface.card)
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(LocalMLXTheme.Surface.sidebar)
        .tint(LocalMLXTheme.accent)
    }
}
