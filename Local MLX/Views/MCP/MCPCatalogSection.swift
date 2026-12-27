import SwiftUI

/// The presets that can be added as disabled servers.
struct MCPCatalogSection: View {
    let presets: [LocalMCPServerPreset]
    let servers: [LocalMCPServerConfiguration]
    let onAdd: (LocalMCPServerPreset) -> Void

    var body: some View {
        Section("Catalog") {
            ForEach(presets) { preset in
                MCPCatalogRow(
                    preset: preset,
                    isAdded: servers.contains { LocalMCPServerPreset.matching($0) == preset },
                    onAdd: { onAdd(preset) }
                )
            }
        }
    }
}

private struct MCPCatalogRow: View {
    let preset: LocalMCPServerPreset
    let isAdded: Bool
    let onAdd: () -> Void

    @State private var showsDetails = false

    var body: some View {
        HStack(spacing: 12) {
            MCPIcon(preset: preset)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(preset.displayTitle)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    if preset.usesInternet {
                        Image(systemName: "globe")
                            .font(.caption2)
                            .foregroundStyle(LocalMLXTheme.warningTint)
                            .help("Uses the internet")
                            .accessibilityLabel("Uses the internet")
                    }
                }
                Text(preset.summaryDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 4)

            Button("Details", systemImage: "info.circle") { showsDetails = true }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .localMLXTouchTarget()
                .popover(isPresented: $showsDetails) { details }

            if isAdded {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(LocalMLXTheme.successTint)
                    .accessibilityLabel("Added")
            } else if preset.isSupportedOnCurrentPlatform {
                Button("Add", action: onAdd)
                    .buttonStyle(.bordered)
                    #if os(macOS)
                    .controlSize(.small)
                    #endif
            } else {
                Text("Mac only")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Exactly what adding the preset will run or contact.
    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(preset.displayTitle)
                .font(.headline)
            Text(preset.summaryDescription)
            Label(preset.platformBadge, systemImage: "desktopcomputer")
            Label(preset.requirementsSummary, systemImage: "shippingbox")
            Label(preset.permissionScope, systemImage: "lock.shield")
            let names = preset.defaultConfiguration.environmentNames
            if !names.isEmpty {
                Label("Needs a value for \(names.joined(separator: ", "))", systemImage: "key")
            }
            Text(verbatim: preset.launchSummary)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 280, alignment: .leading)
        .padding(LocalMLXTheme.Spacing.lg)
        .presentationCompactAdaptation(.popover)
    }
}
