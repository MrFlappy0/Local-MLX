import SwiftUI

/// Searchable category list of the standalone settings layout.
struct SettingsSidebar: View {
    @Binding var searchText: String
    let categories: [SettingsCategory]
    let selectedCategory: SettingsCategory
    let onSelect: (SettingsCategory) -> Void

    private var selection: Binding<SettingsCategory?> {
        Binding(
            get: { selectedCategory },
            set: { if let category = $0 { onSelect(category) } }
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
                List(selection: selection) {
                    // Same groups and order as the settings shell of the main window.
                    ForEach(SettingsGroup.all) { group in
                        let listed = group.categories.filter(categories.contains)
                        if !listed.isEmpty {
                            Section(group.title) {
                                ForEach(listed, id: \.self) { category in
                                    Label(category.title, systemImage: category.symbol)
                                        .tag(category)
                                }
                            }
                        }
                    }
                }
                .listStyle(.sidebar)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(LocalMLXTheme.surface)
    }
}
