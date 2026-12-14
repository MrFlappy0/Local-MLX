import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

enum LocalMLXClipboard {
    static func copy(_ string: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)
        #else
        UIPasteboard.general.string = string
        #endif
    }
}

struct CopyFeedbackButton: View {
    let textToCopy: String
    var title: LocalizedStringKey = "Copy"
    var copiedTitle: LocalizedStringKey = "Copied"
    var showLabel: Bool = true
    var font: Font = .caption.weight(.medium)

    @State private var didCopy = false

    var body: some View {
        Button {
            LocalMLXClipboard.copy(textToCopy)
            didCopy = true
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.5))
                didCopy = false
            }
        } label: {
            if showLabel {
                Label(didCopy ? copiedTitle : title, systemImage: didCopy ? "checkmark" : "doc.on.doc")
                    .font(font)
                    .foregroundStyle(didCopy ? LocalMLXTheme.accent : .secondary)
            } else {
                Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                    .font(font)
                    .foregroundStyle(didCopy ? LocalMLXTheme.accent : .secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(didCopy ? copiedTitle : title)
    }
}
