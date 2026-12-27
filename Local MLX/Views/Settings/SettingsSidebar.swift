import SwiftUI

/// Searchable category list of the standalone settings layout.
struct SettingsSidebar: View {
    @Binding var searchText: String
    let categories: [SettingsCategory]
    let selectedCategory: SettingsCategory
    let onSelect: (SettingsCategory) -> Void

    private var listed: [SettingsHub] {
        SettingsHub.all.filter { !$0.categories.filter(categories.contains).isEmpty }
    }

    private var selection: Binding<String?> {
        Binding(
            get: { SettingsHub.containing(.category(selectedCategory))?.id },
            set: { id in
                guard let hub = SettingsHub.all.first(where: { $0.id == id }),
                      !hub.categories.contains(selectedCategory),
                      let first = hub.categories.first(where: categories.contains)
                else { return }
                onSelect(first)
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Search settings", text: $searchText)
                    .textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .localMLXSurface(cornerRadius: LocalMLXTheme.compactCornerRadius)
            .padding(.horizontal, 12)
            .padding(.top, 12)

            if categories.isEmpty {
                ContentUnavailableView.search(text: searchText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Same entries and order as the settings shell of the main window.
                List(listed, selection: selection) { hub in
                    Label(hub.title, systemImage: hub.destinations[0].symbol)
                        .tag(hub.id)
                }
                .listStyle(.sidebar)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(LocalMLXTheme.surface)
    }
}
