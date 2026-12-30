import SwiftUI

/// Searchable category list of the standalone settings layout.
struct SettingsSidebar: View {
    @Binding var searchText: String
    let categories: [SettingsCategory]
    let selectedCategory: SettingsCategory
    let onSelect: (SettingsCategory) -> Void

    private var listed: [SettingsGroup] {
        SettingsGroup.all.filter { !$0.categories.filter(categories.contains).isEmpty }
    }

    private var selection: Binding<SettingsCategory?> {
        Binding(
            get: { selectedCategory },
            set: { if let category = $0 { onSelect(category) } }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: LocalMLXTheme.Spacing.sm) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .accessibilityHidden(true)
                TextField("Search settings", text: $searchText)
                    .textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .localMLXSurface(cornerRadius: LocalMLXTheme.compactCornerRadius)
            .padding(.horizontal, LocalMLXTheme.Spacing.md)
            .padding(.top, LocalMLXTheme.Spacing.md)

            if categories.isEmpty {
                ContentUnavailableView.search(text: searchText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Same groups and order as the settings list of the main window.
                List(selection: selection) {
                    ForEach(listed) { group in
                        Section(group.title) {
                            ForEach(group.categories.filter(categories.contains)) { category in
                                Label(category.title, systemImage: category.symbol)
                                    .listItemTint(.monochrome)
                                    .tag(category)
                            }
                        }
                    }
                }
                .listStyle(.sidebar)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(LocalMLXTheme.Surface.sidebar)
    }
}
