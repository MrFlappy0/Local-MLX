import SwiftUI

enum LibraryKindFilter: String, CaseIterable, Identifiable {
    case all
    case text
    case vision

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .all: "All"
        case .text: "Text"
        case .vision: "Vision"
        }
    }

    func matches(_ model: LocalModel) -> Bool {
        switch self {
        case .all: true
        case .text: model.kind == .text
        case .vision: model.kind == .vision
        }
    }
}

/// Search field and kind chips for the installed models.
struct ModelLibraryFilterBar: View {
    @Binding var searchText: String
    @Binding var kindFilter: LibraryKindFilter

    private var hasActiveFilter: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || kindFilter != .all
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: LocalMLXTheme.Spacing.md) {
                searchField
                    .frame(minWidth: 240)
                kindFilterChips
                    .fixedSize(horizontal: true, vertical: false)
            }

            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
                searchField
                kindFilterChips
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("Filter installed models…", text: $searchText)
                .textFieldStyle(.plain)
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
        .padding(.vertical, 8)
        #endif
        .background(
            LocalMLXTheme.subtleFill,
            in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous)
        )
    }

    private var kindFilterChips: some View {
        LocalMLXFlowLayout(spacing: 8, lineSpacing: 6) {
            ForEach(LibraryKindFilter.allCases) { option in
                LocalMLXFilterChip(
                    title: option.title,
                    isSelected: kindFilter == option
                ) {
                    kindFilter = option
                }
            }
            if hasActiveFilter {
                Button("Reset") {
                    searchText = ""
                    kindFilter = .all
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }
        }
    }
}
