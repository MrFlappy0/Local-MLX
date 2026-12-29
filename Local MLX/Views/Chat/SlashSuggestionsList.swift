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
                                    .foregroundStyle(isSelected ? LocalMLXTheme.accent : LocalMLXTheme.Ink.secondary)
                                    .frame(width: suggestionIconSize, height: suggestionIconSize)
                                    .background(
                                        isSelected ? LocalMLXTheme.Surface.card : LocalMLXTheme.Surface.well,
                                        in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.inline, style: .continuous)
                                    )

                                HStack(spacing: 6) {
                                    Text(suggestion.displayTitle)
                                        .font(.subheadline.weight(.semibold).monospaced())
                                        .foregroundStyle(LocalMLXTheme.Ink.primary)
                                        .lineLimit(1)
                                        .fixedSize()
                                    if let hint = suggestion.argumentHint {
                                        Text(hint)
                                            .font(.caption.monospaced())
                                            .foregroundStyle(LocalMLXTheme.Ink.secondary)
                                            .lineLimit(1)
                                    }
                                }

                                Spacer(minLength: 8)

                                if let subtitleKey = suggestion.subtitleKey {
                                    Text(localizedString(String.LocalizationValue(subtitleKey), locale: locale))
                                        .font(.caption)
                                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                                        .lineLimit(1)
                                } else if let subtitleLiteral = suggestion.subtitleLiteral {
                                    Text(subtitleLiteral)
                                        .font(.caption)
                                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                isSelected ? LocalMLXTheme.Surface.selection : .clear,
                                in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous)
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
            .background(LocalMLXTheme.Surface.card)
            .clipShape(RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous)
                    .strokeBorder(LocalMLXTheme.hairline, lineWidth: 1)
            }
            .onChange(of: activeIndex) { _, newIndex in
                guard suggestions.indices.contains(newIndex) else { return }
                proxy.scrollTo(suggestions[newIndex].id, anchor: .center)
            }
        }
    }
}
