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

    var symbol: String {
        switch self {
        case .shorter: "arrow.down.right.and.arrow.up.left"
        case .moreDetail: "text.append"
        case .simpler: "lightbulb"
        case .example: "list.bullet.rectangle"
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
        LocalMLXFlowLayout(spacing: 8, lineSpacing: 8) {
            ForEach(ChatFollowUp.allCases) { followUp in
                Button {
                    onChoose(followUp)
                } label: {
                    Label(followUp.title, systemImage: followUp.symbol)
                        .font(.caption)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(LocalMLXTheme.cardBackground, in: Capsule())
                        .overlay {
                            Capsule().strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
                        }
                        .contentShape(Capsule())
                        .localMLXTouchTarget()
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
    }
}
