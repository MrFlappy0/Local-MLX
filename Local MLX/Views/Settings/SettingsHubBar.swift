import SwiftUI

extension View {
    /// Puts the pages of the current settings entry above it, when it has several.
    func settingsHubBar(
        _ current: SettingsDestination?,
        categories: [SettingsCategory]? = nil,
        onSelect: @escaping (SettingsDestination) -> Void
    ) -> some View {
        let bar = Group {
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
        #if os(macOS)
        // Stacked rather than floating: AppKit split views ignore the safe area, and the chips
        // ended up on top of their first rows.
        let isSettingsPage = if case .category = current { true } else { false }
        return VStack(spacing: 0) {
            bar
            frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(isSettingsPage ? LocalMLXTheme.groupedBackground : LocalMLXTheme.canvasBackground)
        #else
        // A bar rather than an inset: the page keeps its own background and blurs under the chips.
        return safeAreaBar(edge: .top, spacing: 0) { bar }
        #endif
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
    }
}
