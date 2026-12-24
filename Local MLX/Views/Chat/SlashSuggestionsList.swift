import SwiftUI

/// Scrollable slash-command popup shown above the composer; keeps the highlighted row visible.
struct SlashSuggestionsList: View {
    let suggestions: [SlashCommandSuggestion]
    let activeIndex: Int
    let onSelect: (SlashCommandSuggestion) -> Void

    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .body) private var typeScale: CGFloat = 1

    private var suggestionIconSize: CGFloat { 22 * typeScale }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(suggestions.enumerated()), id: \.element.id) { index, suggestion in
                        let isSelected = index == activeIndex
                        Button {
                            onSelect(suggestion)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: suggestion.iconName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(isSelected ? LocalMLXTheme.accent : .secondary)
                                    .frame(width: suggestionIconSize, height: suggestionIconSize)
                                    .background(
                                        isSelected ? LocalMLXTheme.accentWash : LocalMLXTheme.subtleFill,
                                        in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.inline, style: .continuous)
                                    )

                                HStack(spacing: 6) {
                                    Text(suggestion.displayTitle)
                                        .font(.subheadline.weight(.semibold).monospaced())
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                        .fixedSize()
                                    if let hint = suggestion.argumentHint {
                                        Text(hint)
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }

                                Spacer(minLength: 8)

                                if let subtitleKey = suggestion.subtitleKey {
                                    Text(localizedString(String.LocalizationValue(subtitleKey), locale: locale))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                } else if let subtitleLiteral = suggestion.subtitleLiteral {
                                    Text(subtitleLiteral)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                isSelected ? LocalMLXTheme.accentWash : .clear,
                                in: RoundedRectangle(cornerRadius: LocalMLXTheme.compactCornerRadius, style: .continuous)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(suggestion.id)
                    }
                }
                .padding(6)
            }
            .frame(maxHeight: 220)
            .localMLXFloatingGlass()
            .onChange(of: activeIndex) { _, newIndex in
                guard suggestions.indices.contains(newIndex) else { return }
                proxy.scrollTo(suggestions[newIndex].id, anchor: .center)
            }
        }
    }
}
