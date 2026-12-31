import SwiftUI

/// Featured families as a compact set of choices: one tap searches for a family's builds.
struct ModelFamilyPicker: View {
    let families: [ModelFamily]
    let installedCount: (ModelFamily) -> Int
    let onSelect: (ModelFamily) -> Void

    var body: some View {
        LocalMLXFlowLayout(spacing: LocalMLXTheme.Spacing.sm, lineSpacing: LocalMLXTheme.Spacing.sm) {
            ForEach(families) { family in
                let installed = installedCount(family)
                Button { onSelect(family) } label: {
                    HStack(spacing: LocalMLXTheme.Spacing.xs) {
                        ModelFamilyIcon(family: family, size: 20)
                        Text(verbatim: family.name)
                        if installed > 0 {
                            Image(systemName: "checkmark.circle.fill")
                                .accessibilityHidden(true)
                        }
                    }
                }
                .buttonStyle(.gaugeFilterChip(isActive: false))
                .accessibilityValue(installed > 0 ? Text("\(installed) installed") : Text(verbatim: ""))
                .accessibilityHint(Text(family.summary))
                .help(Text(family.summary))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// What the searched family is, above its results.
struct ModelFamilyHeader: View {
    let family: ModelFamily
    let installedCount: Int

    var body: some View {
        HStack(alignment: .top, spacing: LocalMLXTheme.Spacing.md) {
            ModelFamilyIcon(family: family, size: 36)
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.xs) {
                HStack(spacing: LocalMLXTheme.Spacing.sm) {
                    Text(verbatim: family.name)
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    if installedCount > 0 {
                        Text("\(installedCount) installed")
                            .font(.caption)
                            .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    }
                }
                Text(family.summary)
                    .font(.caption)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                LocalMLXFlowLayout(spacing: LocalMLXTheme.Spacing.sm, lineSpacing: LocalMLXTheme.Spacing.xs) {
                    ForEach(family.capabilities) { ModelCapabilityBadge(capability: $0) }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, LocalMLXTheme.Spacing.xs)
    }
}
