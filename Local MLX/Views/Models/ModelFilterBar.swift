import SwiftUI

/// Search field with one filter menu beside it, shared by the library and the catalog.
struct ModelFilterBar<Filters: View>: View {
    @Binding var searchText: String
    let prompt: LocalizedStringKey
    var isFiltering = false
    var onSubmit: () -> Void = {}
    @ViewBuilder let filters: Filters

    var body: some View {
        HStack(spacing: LocalMLXTheme.Spacing.sm) {
            searchField
            Menu {
                filters
            } label: {
                Label("Filter and Sort", systemImage: isFiltering
                    ? "line.3.horizontal.decrease.circle.fill"
                    : "line.3.horizontal.decrease.circle")
                    .font(.title3)
            }
            .pickerStyle(.menu)
            .menuStyle(.button)
            .buttonStyle(.gaugeIcon(isActive: isFiltering))
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityValue(isFiltering ? Text("Filters active") : Text(verbatim: ""))
        }
    }

    private var searchField: some View {
        HStack(spacing: LocalMLXTheme.Spacing.sm) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .accessibilityHidden(true)
            TextField(prompt, text: $searchText)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .onSubmit(onSubmit)
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                        #if os(iOS)
                        .frame(minWidth: 44, minHeight: 44)
                        #endif
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear Search")
            }
        }
        .padding(.horizontal, LocalMLXTheme.Spacing.md)
        #if os(iOS)
        .frame(minHeight: 44)
        #else
        .padding(.vertical, 7)
        #endif
        .background(LocalMLXTheme.Surface.well, in: Capsule())
    }
}
