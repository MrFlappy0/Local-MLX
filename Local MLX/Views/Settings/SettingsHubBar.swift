import SwiftUI

extension View {
    /// Puts the pages of the current settings entry above it, when it has several.
    func settingsHubBar(
        _ current: SettingsDestination?,
        categories: [SettingsCategory]? = nil,
        onSelect: @escaping (SettingsDestination) -> Void
    ) -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            if let current, let hub = SettingsHub.containing(current) {
                // A settings window has no workspaces, only pages.
                let destinations = categories.map { listed in
                    hub.categories.filter(listed.contains).map(SettingsDestination.category)
                } ?? hub.destinations
                if destinations.count > 1 {
                    SettingsHubBar(destinations: destinations, current: current, onSelect: onSelect)
                }
            }
        }
    }
}

private struct SettingsHubBar: View {
    let destinations: [SettingsDestination]
    let current: SettingsDestination
    let onSelect: (SettingsDestination) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(destinations) { destination in
                    LocalMLXFilterChip(
                        title: destination.title,
                        symbol: destination.symbol,
                        isSelected: destination == current
                    ) {
                        onSelect(destination)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
        .background(.bar)
    }
}
