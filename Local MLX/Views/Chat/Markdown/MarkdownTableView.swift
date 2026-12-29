import SwiftUI

struct MarkdownTableView: View {
    let headers: [String]
    let alignments: [MarkdownTableAlignment]
    let rows: [[String]]

    var body: some View {
        ScrollView(.horizontal) {
            Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    ForEach(Array(headers.enumerated()), id: \.offset) { columnIndex, header in
                        cellText(header, isHeader: true, alignment: alignment(for: columnIndex))
                            .background(LocalMLXTheme.Surface.well)
                    }
                }

                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    Divider()
                        .overlay(LocalMLXTheme.hairline)
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { columnIndex, value in
                            cellText(value, isHeader: false, alignment: alignment(for: columnIndex))
                        }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .clipShape(RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous)
                .strokeBorder(LocalMLXTheme.hairline, lineWidth: 1)
        }
        // Code, tables and formulas read left to right in every language.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func alignment(for columnIndex: Int) -> Alignment {
        guard columnIndex < alignments.count else { return .leading }
        switch alignments[columnIndex] {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    private func cellText(_ raw: String, isHeader: Bool, alignment: Alignment) -> some View {
        InlineMarkdownText(source: raw)
            .font(isHeader ? .callout.weight(.semibold) : .callout)
            .textSelection(.enabled)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minWidth: 96, maxWidth: .infinity, alignment: alignment)
    }
}
