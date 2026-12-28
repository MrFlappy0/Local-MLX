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
                    .labelStyle(.iconOnly)
                    .font(.title3)
                    .localMLXTouchTarget()
            }
            .pickerStyle(.menu)
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityValue(isFiltering ? Text("Filters active") : Text(verbatim: ""))
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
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
                        .foregroundStyle(.secondary)
                        #if os(iOS)
                        .frame(minWidth: 44, minHeight: 44)
                        #endif
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear Search")
            }
        }
        .padding(.horizontal, 12)
        #if os(iOS)
        .frame(minHeight: 44)
        #else
        .padding(.vertical, 7)
        #endif
        .background(LocalMLXTheme.subtleFill, in: Capsule())
    }
}
