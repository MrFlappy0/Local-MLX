import SwiftUI

/// The icon row under a reply: versions, copy, continue, edit or regenerate, read aloud and "…".
struct ChatMessageActions<MoreActions: View>: View {
    let message: ChatMessage
    let isGenerating: Bool
    let canEdit: Bool
    let canRegenerate: Bool
    let canSwitchVersion: Bool
    let canContinue: Bool
    let hasMoreActions: Bool
    let isCopied: Bool
    let onCopy: () -> Void
    let onContinue: () -> Void
    let onEdit: () -> Void
    let onRegenerate: () -> Void
    let onSelectVersion: (Int) -> Void
    @ViewBuilder let moreActions: () -> MoreActions

    var body: some View {
        LocalMLXFlowLayout(spacing: 2, lineSpacing: 4) {
            if message.role == .assistant, message.versionCount > 1, canSwitchVersion {
                versionSelector
            }

            if hasFinishedReply {
                Button(action: onCopy) {
                    Label(isCopied ? "Copied" : "Copy", systemImage: isCopied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.gaugeIcon(isActive: isCopied))
                .help(isCopied ? "Copied" : "Copy Response")
                .accessibilityLabel(isCopied ? "Copied" : "Copy Response")
            }

            if canContinue {
                Button(action: onContinue) {
                    Label("Continue Reply", systemImage: "arrow.forward.to.line")
                }
                .buttonStyle(.gaugeChip(isActive: true))
                .help("This reply reached the maximum output length.")
                .accessibilityHint("This reply reached the maximum output length.")
            }

            if canEdit {
                Button(action: onEdit) {
                    Label("Edit Prompt", systemImage: "pencil")
                }
                .buttonStyle(.gaugeIcon)
                .help("Edit this question and branch the conversation from here.")
                .accessibilityHint("Edit this question and branch the conversation from here.")
            } else if canRegenerate {
                Button(action: onRegenerate) {
                    Label("Regenerate Response", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.gaugeIcon)
                .help("Regenerate this response.")
                .accessibilityHint("Regenerate this response.")
            }

            if hasFinishedReply {
                ResponseSpeechPlaybackControls(text: message.content)
            }

            if hasMoreActions {
                Menu {
                    moreActions()
                } label: {
                    Label("More Actions", systemImage: "ellipsis")
                }
                .menuStyle(.button)
                .buttonStyle(.gaugeIcon)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("More Actions")
            }
        }
        .font(.footnote)
    }

    private var hasFinishedReply: Bool {
        message.role == .assistant && !message.content.isEmpty && !isGenerating
    }

    private var versionSelector: some View {
        let current = message.activeVersionIndex ?? (message.versionCount - 1)
        return HStack(spacing: 2) {
            Button {
                onSelectVersion(max(current - 1, 0))
            } label: {
                Label("Previous response version", systemImage: "chevron.backward")
            }
            .buttonStyle(.gaugeIcon)
            .disabled(current <= 0)

            Text("\(message.currentVersionNumber)/\(message.versionCount)")
                .font(LocalMLXTheme.Typography.readout)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)

            Button {
                onSelectVersion(min(current + 1, message.versionCount - 1))
            } label: {
                Label("Next response version", systemImage: "chevron.forward")
            }
            .buttonStyle(.gaugeIcon)
            .disabled(current >= message.versionCount - 1)
            .accessibilityHint("Show the next version of this response")
        }
    }
}

/// Actions on the leading edge and measures on the trailing one, or below when they do not fit.
/// A layout rather than `ViewThatFits`, so that the buttons keep their state when the width changes.
nonisolated struct ChatActionsLineLayout: Layout {
    var spacing: CGFloat = 12
    var lineSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let oneLine = sizes.reduce(0) { $0 + $1.width } + spacing * CGFloat(max(sizes.count - 1, 0))
        let width = proposal.width ?? oneLine
        if oneLine <= width {
            return CGSize(width: width, height: sizes.map(\.height).max() ?? 0)
        }
        let stacked = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
        let height = stacked.reduce(0) { $0 + $1.height } + lineSpacing * CGFloat(max(stacked.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let oneLine = sizes.reduce(0) { $0 + $1.width } + spacing * CGFloat(max(sizes.count - 1, 0))
        if oneLine <= bounds.width {
            for (index, subview) in subviews.enumerated() {
                // The last of two goes to the trailing edge.
                let isTrailing = index > 0
                subview.place(
                    at: CGPoint(x: isTrailing ? bounds.maxX : bounds.minX, y: bounds.midY),
                    anchor: isTrailing ? .trailing : .leading,
                    proposal: ProposedViewSize(sizes[index])
                )
            }
        } else {
            var y = bounds.minY
            for subview in subviews {
                let proposed = ProposedViewSize(width: bounds.width, height: nil)
                subview.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: proposed)
                y += subview.sizeThatFits(proposed).height + lineSpacing
            }
        }
    }
}

/// The less frequent actions, behind "…" and in the context menu.
struct ChatMessageMoreActions: View {
    let message: ChatMessage
    let hasFinishedReply: Bool
    let canBranch: Bool
    /// Empty when the reply cannot be tried with another model.
    let alternativeModels: [LocalModel]
    let onExport: (ExportFormat) -> Void
    let onBranch: () -> Void
    let onRegenerateWithModel: (LocalModel) -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        if hasFinishedReply {
            ShareLink(item: message.content) {
                Label("Share Response", systemImage: "square.and.arrow.up")
            }
            Button("Export as PDF", systemImage: "doc.richtext") { onExport(.pdf) }
            Button("Export as Word", systemImage: "doc.text") { onExport(.word) }
            Button("Report a Problem", systemImage: "exclamationmark.bubble") { openURL(ContentPolicy.reportURL) }
        }
        if canBranch, !message.content.isEmpty {
            Button("Branch in New Chat", systemImage: "arrow.triangle.branch", action: onBranch)
        }
        if !alternativeModels.isEmpty {
            Menu("Try with…", systemImage: "arrow.triangle.2.circlepath") {
                ForEach(alternativeModels) { candidate in
                    Button(candidate.name) { onRegenerateWithModel(candidate) }
                }
            }
        }
    }
}
