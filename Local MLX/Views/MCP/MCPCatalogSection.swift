import SwiftUI

/// The searchable list of presets that can be added as disabled servers.
struct MCPCatalogSection: View {
    let servers: [LocalMCPServerConfiguration]
    @Binding var searchText: String
    @Binding var selectedCategory: LocalMCPIntegrationCategory?
    let onAdd: (LocalMCPServerPreset) -> Void

    private var filteredPresets: [LocalMCPServerPreset] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return LocalMCPServerPreset.allCases.filter { preset in
            if let selectedCategory, preset.category != selectedCategory {
                return false
            }
            guard !query.isEmpty else { return true }
            return preset.displayTitle.localizedStandardContains(query)
                || preset.summaryDescription.localizedStandardContains(query)
                || preset.category.displayTitle.localizedStandardContains(query)
        }
    }

    var body: some View {
        Section("Integration Catalog (\(LocalMCPServerPreset.allCases.count))") {
            HStack(spacing: LocalMLXTheme.Spacing.sm) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Filter integrations…", text: $searchText, prompt: Text("Filter integrations…"))
                    .textFieldStyle(.plain)
                    .labelsHidden()
                    .accessibilityLabel("Filter integrations…")
            }

            LocalMLXFlowLayout(spacing: 6, lineSpacing: 6) {
                LocalMLXFilterChip(title: "All", isSelected: selectedCategory == nil) {
                    selectedCategory = nil
                }
                ForEach(LocalMCPIntegrationCategory.allCases) { category in
                    LocalMLXFilterChip(
                        verbatim: category.displayTitle,
                        isSelected: selectedCategory == category
                    ) {
                        selectedCategory = category
                    }
                }
            }

            ForEach(filteredPresets) { preset in
                presetRow(preset)
            }
        }
    }

    private func presetRow(_ preset: LocalMCPServerPreset) -> some View {
        let isAdded = servers.contains { $0.name.caseInsensitiveCompare(preset.defaultConfiguration.name) == .orderedSame }
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: preset.category.symbolName)
                .foregroundStyle(LocalMLXTheme.accent)
                .frame(width: 22)
                .padding(.top, 2)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                LocalMLXFlowLayout(spacing: 6, lineSpacing: 4) {
                    Text(preset.displayTitle)
                        .font(.subheadline.weight(.medium))
                    Text(preset.platformBadge)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(LocalMLXTheme.subtleFill, in: Capsule())
                }
                Text(preset.summaryDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if preset.usesInternet {
                    Label("Uses the internet", systemImage: "globe")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(LocalMLXTheme.warningTint)
                }
                Text("\(preset.requirementsSummary) · \(preset.permissionScope)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(verbatim: preset.launchSummary)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.tertiary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }

            Spacer()

            Button(isAdded ? "Added" : "Add") {
                onAdd(preset)
            }
            .buttonStyle(.bordered)
            #if os(macOS)
            .controlSize(.small)
            #endif
            .disabled(!preset.isSupportedOnCurrentPlatform || isAdded)
        }
        .padding(.vertical, 3)
    }
}
