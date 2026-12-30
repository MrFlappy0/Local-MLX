import SwiftUI

/// Redacted rows that hold the place of a model list while it loads.
struct ModelPlaceholderRows: View {
    let accessibilityTitle: LocalizedStringKey
    var count = 4

    var body: some View {
        VStack(spacing: LocalMLXTheme.Spacing.lg) {
            ProgressView(accessibilityTitle)
                .controlSize(.small)
            rows
        }
        .padding(.horizontal, LocalMLXTheme.Spacing.sm)
        .padding(.vertical, LocalMLXTheme.Spacing.md)
        .foregroundStyle(LocalMLXTheme.Ink.secondary)
    }

    private var rows: some View {
        VStack(spacing: LocalMLXTheme.Spacing.lg) {
            ForEach(0..<count, id: \.self) { _ in
                HStack(spacing: LocalMLXTheme.Spacing.md) {
                    RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous)
                        .fill(LocalMLXTheme.Surface.well)
                        .frame(width: 36, height: 36)
                    VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.xs) {
                        Text(verbatim: "Model name placeholder")
                            .font(.subheadline.weight(.semibold))
                        Text(verbatim: "Publisher · Model facts placeholder")
                            .font(.caption)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .redacted(reason: .placeholder)
        .accessibilityHidden(true)
    }
}

#Preview {
    ModelPlaceholderRows(accessibilityTitle: "Loading Models")
        .frame(width: 330)
}
