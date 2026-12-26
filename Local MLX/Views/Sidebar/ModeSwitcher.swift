import SwiftUI

/// Segmented control at the top of the main screen: one conversation, or two models side by side.
struct ModeSwitcher: View {
    @Binding var section: AppSection?

    var body: some View {
        Picker("Mode", selection: $section) {
            Text("Chat").tag(Optional(AppSection.chat))
            Text("Compare").tag(Optional(AppSection.compare))
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        // Sized to its two words: a wider frame left an uneven capsule around them in the toolbar.
        .fixedSize()
    }
}

#Preview("Mode Switcher") {
    @Previewable @State var section: AppSection? = .chat
    ModeSwitcher(section: $section)
        .padding()
}
