import SwiftUI

/// The web pages a reply was written from.
struct ChatWebSourcesView: View {
    let sources: [WebSource]
    var query: String?

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(sources.enumerated()), id: \.element.id) { index, source in
                    Link(destination: source.url) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(verbatim: "\(index + 1)")
                                .monospacedDigit()
                                .foregroundStyle(LocalMLXTheme.accent)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(verbatim: source.title)
                                    .lineLimit(1)
                                HStack(spacing: 4) {
                                    Text(verbatim: source.siteName)
                                    if let reading = source.reading {
                                        Text(verbatim: "·")
                                        Text(label(for: reading))
                                    }
                                }
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "arrow.up.right")
                                .foregroundStyle(.secondary)
                        }
                        .font(.caption)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(LocalMLXTheme.surface, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous))
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .help(source.url.absoluteString)
                }
            }
            .padding(.top, 8)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Label("Web Sources (\(sources.count))", systemImage: "globe")
                    .font(.caption.weight(.semibold))
                // What left the device stays visible, even folded.
                if let query {
                    Text("Searched for “\(query)”")
                        .font(.caption2)
                        .lineLimit(2)
                        .textSelection(.enabled)
                }
            }
            .foregroundStyle(.secondary)
        }
    }

    private func label(for reading: WebPageReading) -> LocalizedStringKey {
        switch reading {
        case .page: "Page read"
        case .partialPage: "Start of page read"
        case .snippet: "Snippet only"
        }
    }
}
