import SwiftUI

/// The single shape of a model in a list: publisher icon, name, quiet facts, trailing state.
struct ModelRow<Facts: View, Accessory: View>: View {
    let repositoryID: String
    let title: String
    var iconSize: CGFloat = 36
    var isLoaded = false
    @ViewBuilder let facts: Facts
    @ViewBuilder let accessory: Accessory

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: LocalMLXTheme.Spacing.md) {
            ModelFamilyIcon(repositoryID: repositoryID, size: iconSize)
                .overlay(alignment: .bottomTrailing) {
                    if isLoaded {
                        Circle()
                            .fill(LocalMLXTheme.successTint)
                            .frame(width: 9, height: 9)
                            .offset(x: 2, y: 2)
                            .accessibilityHidden(true)
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.subheadline.weight(.semibold))
                    // With very large text a cut name says nothing, so it wraps.
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .truncationMode(.middle)
                facts
                    .font(.caption)
            }
            Spacer(minLength: LocalMLXTheme.Spacing.sm)
            accessory
        }
        .contentShape(Rectangle())
    }
}
