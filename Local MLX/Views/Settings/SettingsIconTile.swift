import SwiftUI

/// The monochrome symbol of a settings destination. Large sizes sit on a quiet tile.
struct SettingsIconTile: View {
    let destination: SettingsDestination
    var scale: CGFloat = 1
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 28

    var body: some View {
        Image(systemName: destination.symbol)
            .font(.system(size: side * scale * 0.52, weight: .semibold))
            .foregroundStyle(LocalMLXTheme.Ink.primary)
            .frame(width: side * scale, height: side * scale)
            .background(scale > 1 ? LocalMLXTheme.subtleFill : .clear, in: .rect(cornerRadius: LocalMLXTheme.Radius.card))
            .accessibilityHidden(true)
    }
}
