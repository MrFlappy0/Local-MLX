import SwiftUI

/// The web pages a reply was written from.
struct ChatWebSourcesView: View {
    let sources: [WebSource]
    var query: String?

    @State private var isExpanded = false

    var body: some View {
        ChatMessageDisclosure(
            title: Text("Web Sources (\(sources.count))"),
            symbol: "globe",
            // What left the device stays visible, even folded.
            caption: query.map { Text("Searched for “\($0)”") },
            isExpanded: $isExpanded
        ) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(sources.enumerated()), id: \.element.id) { index, source in
                    Link(destination: source.url) {
                        row(source, number: index + 1)
                    }
                    .buttonStyle(.plain)
                    .help(source.url.absoluteString)
                }
            }
        }
    }

    private func row(_ source: WebSource, number: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: "\(number)")
                .font(LocalMLXTheme.Typography.readout)
                .foregroundStyle(LocalMLXTheme.accent)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: source.title)
                    .foregroundStyle(LocalMLXTheme.Ink.primary)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text(verbatim: source.siteName)
                    if let reading = source.reading {
                        Text(verbatim: "·")
                        Text(label(for: reading))
                    }
                }
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .lineLimit(1)
            }
            Spacer(minLength: 4)
            Image(systemName: "arrow.up.right")
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
        }
        .font(LocalMLXTheme.Typography.metadata)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .localMLXTouchTarget()
        .contentShape(.rect)
    }

    private func label(for reading: WebPageReading) -> LocalizedStringKey {
        switch reading {
        case .page: "Page read"
        case .partialPage: "Start of page read"
        case .snippet: "Snippet only"
        }
    }
}
