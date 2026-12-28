import SwiftUI

/// One-tap follow-ups offered under the latest reply.
enum ChatFollowUp: CaseIterable, Identifiable {
    case shorter
    case moreDetail
    case simpler
    case example

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .shorter: "Shorter"
        case .moreDetail: "More Detail"
        case .simpler: "Simpler"
        case .example: "Give an Example"
        }
    }

    var prompt: String {
        switch self {
        case .shorter: localizedString("Rewrite your last answer, much shorter.")
        case .moreDetail: localizedString("Expand your last answer with more detail.")
        case .simpler: localizedString("Explain your last answer in simpler words.")
        case .example: localizedString("Give a concrete example of your last answer.")
        }
    }
}

struct ChatFollowUpBar: View {
    let onChoose: (ChatFollowUp) -> Void

    var body: some View {
        // One quiet line, scrolling when it does not fit.
        ScrollView(.horizontal) {
            HStack(spacing: LocalMLXTheme.Spacing.sm) {
                ForEach(ChatFollowUp.allCases) { followUp in
                    Button {
                        onChoose(followUp)
                    } label: {
                        Text(followUp.title)
                            .font(.caption)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(LocalMLXTheme.subtleFill, in: Capsule())
                            .contentShape(Capsule())
                            .localMLXTouchTarget()
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }
}
