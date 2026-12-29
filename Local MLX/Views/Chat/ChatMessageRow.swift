import SwiftUI
import UniformTypeIdentifiers

struct ChatMessageRow: View, Equatable {
    let message: ChatMessage
    let displayModelName: String
    let isGenerating: Bool
    let isThinking: Bool
    var isSearchingWeb = false
    var isSummarizing = false
    let isLatestAssistant: Bool
    let isBeingEdited: Bool
    let canEdit: Bool
    let canRegenerate: Bool
    let canSwitchVersion: Bool
    let canContinue: Bool
    let canBranch: Bool
    let availableModels: [LocalModel]
    let citations: [DocumentTextSegment]
    var webSources: [WebSource] = []
    var webQuery: String?
    let onEdit: () -> Void
    let onRegenerate: () -> Void
    let onRegenerateWithModel: (LocalModel) -> Void
    let onSelectVersion: (Int) -> Void
    let onContinue: () -> Void
    let onBranch: () -> Void
    let onPreviewArtifact: (MarkdownArtifactPreviewRequest) -> Void
    var onQuote: () -> Void = {}
    var canRemember = false
    var onRemember: () -> Void = {}
    /// The current match of "Find in Conversation".
    var isFindMatch = false
    /// False when the previous reply came from the same model.
    var showsModelName = true
    /// Set on the reply being written while its prompt is prefilled, in whole percents.
    var prefillProgress: Double?

    /// Folded from the start, then as the reader leaves it.
    @State private var isReasoningExpanded = false
    @State private var isHovered = false
    @State private var copiedResponse = false
    @State private var exportedReply: ConversationExportDocument?
    @State private var isExportingReply = false

    /// Compares what the row draws. Closures are left out: the transcript keeps them current.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.message == rhs.message
            && lhs.displayModelName == rhs.displayModelName
            && lhs.isGenerating == rhs.isGenerating
            && lhs.isThinking == rhs.isThinking
            && lhs.isLatestAssistant == rhs.isLatestAssistant
            && lhs.isBeingEdited == rhs.isBeingEdited
            && lhs.canEdit == rhs.canEdit
            && lhs.canRegenerate == rhs.canRegenerate
            && lhs.canSwitchVersion == rhs.canSwitchVersion
            && lhs.canContinue == rhs.canContinue
            && lhs.canBranch == rhs.canBranch
            && lhs.availableModels == rhs.availableModels
            && lhs.citations == rhs.citations
            && lhs.webSources == rhs.webSources
            && lhs.webQuery == rhs.webQuery
            && lhs.isSearchingWeb == rhs.isSearchingWeb
            && lhs.isSummarizing == rhs.isSummarizing
            && lhs.canRemember == rhs.canRemember
            && lhs.isFindMatch == rhs.isFindMatch
            && lhs.showsModelName == rhs.showsModelName
            && lhs.prefillProgress == rhs.prefillProgress
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if message.role == .assistant {
                messageContent
                Spacer(minLength: 16)
            } else {
                Spacer(minLength: 48)
                messageContent
            }
        }
        .frame(maxWidth: .infinity, alignment: message.role == .assistant ? .leading : .trailing)
        // Drawn outside the row, so highlighting does not move the text.
        .background {
            if isFindMatch {
                RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous)
                    .fill(LocalMLXTheme.accentWash)
                    .strokeBorder(LocalMLXTheme.accent, lineWidth: 1.5)
                    .padding(-8)
            }
        }
        .accessibilityAddTraits(isFindMatch ? .isSelected : [])
        .fileExporter(
            isPresented: $isExportingReply,
            document: exportedReply,
            contentType: exportedReply?.contentType ?? .pdf,
            defaultFilename: ConversationExport.filename(
                String(message.content.prefix(40)),
                format: exportedReply?.contentType == .pdf ? .pdf : .word
            )
        ) { _ in
            exportedReply = nil
        }
        #if os(macOS)
        .onHover { hovering in
            isHovered = hovering
        }
        #endif
    }

    private var showsActionLine: Bool {
        #if os(macOS)
        isHovered || isLatestAssistant || copiedResponse || message.versionCount > 1
        #else
        true
        #endif
    }

    private var messageContent: some View {
        VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 2) {
            Group {
                if message.role == .user {
                    userBubble
                } else {
                    reply
                }
            }
            #if os(macOS)
            .onTapGesture(count: 2) {
                if message.role == .user, canEdit { onEdit() }
            }
            #endif
            .contextMenu { allActions }
            .accessibilityActions { allActions }

            if message.role == .user, canEdit {
                Button(action: onEdit) {
                    Label("Edit Prompt", systemImage: "pencil")
                }
                .buttonStyle(.gaugeIcon)
                .font(.footnote)
                .help("Edit this question and branch the conversation from here.")
                .accessibilityHint("Edit this question and branch the conversation from here.")
                .opacity(showsActionLine ? 1 : 0)
            }
        }
    }

    private var userBubble: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !message.content.isEmpty {
                Text(message.content)
                    .font(.body)
                    .lineSpacing(5)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            attachmentStrip
        }
        .foregroundStyle(LocalMLXTheme.Ink.primary)
        .padding(.horizontal, LocalMLXTheme.Spacing.lg)
        .padding(.vertical, 10)
        .frame(maxWidth: ChatStyle.userBubbleMaxWidth, alignment: .leading)
        .background(
            ChatStyle.userBubbleFill,
            in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.card, style: .continuous)
                .strokeBorder(isBeingEdited ? LocalMLXTheme.accent : Color.clear, lineWidth: 1.5)
        }
    }

    private var reply: some View {
        let extracted = ToolEventCardExtractor.extract(from: message.content)
        let reasoning = message.reasoningContent ?? ""

        return VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
            if showsModelName {
                ChatMessageModelName(modelName: displayModelName)
            }

            if !reasoning.isEmpty {
                ChatReasoningDisclosure(
                    reasoning: reasoning,
                    tokenCount: message.generationMetrics?.reasoningTokenCount ?? 0,
                    isThinking: isThinking,
                    isGenerating: isGenerating,
                    onPreviewArtifact: onPreviewArtifact,
                    isExpanded: $isReasoningExpanded
                )
            }

            ForEach(extracted.cards) { card in
                ChatToolCardDisclosure(title: Text(card.kindTitle), symbol: card.iconName, payload: card.payload)
            }

            if !extracted.cleanedText.isEmpty {
                MarkdownMessageView(
                    text: extracted.cleanedText,
                    isStreaming: isGenerating,
                    onPreviewArtifact: onPreviewArtifact
                )
            }

            if isGenerating, prefillProgress != nil
                || (extracted.cleanedText.isEmpty && reasoning.isEmpty && extracted.cards.isEmpty) {
                ChatReplyStatus(
                    isSummarizing: isSummarizing,
                    isSearchingWeb: isSearchingWeb,
                    prefillProgress: prefillProgress
                )
            }

            attachmentStrip

            if !webSources.isEmpty {
                ChatWebSourcesView(sources: webSources, query: webQuery)
            }

            if !isGenerating, !citations.isEmpty {
                ChatMessageSources(citations: citations)
            }

            footer
        }
        .foregroundStyle(LocalMLXTheme.Ink.primary)
        .frame(maxWidth: ChatStyle.columnWidth, alignment: .leading)
        // The name is still read when it is not repeated above the reply.
        .accessibilityElement(children: .contain)
        .accessibilityLabel(showsModelName ? Text(verbatim: "") : Text("Model: \(displayModelName)"))
    }

    @ViewBuilder
    private var attachmentStrip: some View {
        if let attachments = message.attachments, !attachments.isEmpty {
            ChatMessageAttachments(attachments: attachments)
        }
    }

    /// Actions and measures on one quiet line. It keeps its height while hidden.
    @ViewBuilder
    private var footer: some View {
        let hasActions = canEdit || canRegenerate || hasFinishedReply
        let metrics = isGenerating ? nil : message.generationMetrics
        if hasActions || metrics != nil {
            ChatActionsLineLayout {
                Group {
                    if hasActions {
                        actions
                    } else {
                        Color.clear.frame(width: 0, height: LocalMLXTheme.Metrics.iconButton)
                    }
                }
                // The first button is wider than its icon: keep the icon on the text's edge.
                .padding(.leading, hasActions ? actionInset : 0)

                if let metrics {
                    GenerationMetricsView(metrics: metrics)
                }
            }
            .opacity(showsActionLine ? 1 : 0)
        }
    }

    private var actions: some View {
        ChatMessageActions(
            message: message,
            isGenerating: isGenerating,
            canEdit: canEdit,
            canRegenerate: canRegenerate,
            canSwitchVersion: canSwitchVersion,
            canContinue: canContinue,
            hasMoreActions: hasMoreActions,
            isCopied: copiedResponse,
            onCopy: copyResponse,
            onContinue: onContinue,
            onEdit: onEdit,
            onRegenerate: onRegenerate,
            onSelectVersion: onSelectVersion
        ) {
            moreActions
        }
    }

    #if os(iOS)
    private var actionInset: CGFloat { -14 }
    #else
    private var actionInset: CGFloat { -7 }
    #endif

    private var hasFinishedReply: Bool {
        message.role == .assistant && !message.content.isEmpty && !isGenerating
    }

    private var canRegenerateWithOtherModel: Bool {
        !canEdit && canRegenerate && availableModels.count > 1
    }

    private var hasMoreActions: Bool {
        hasFinishedReply || (canBranch && !message.content.isEmpty) || canRegenerateWithOtherModel
    }

    private func exportReply(as format: ExportFormat) {
        let data = ConversationExport.data(for: ConversationExport.elements(forReply: message), as: format)
        exportedReply = ConversationExportDocument(data: data, contentType: format.contentType)
        isExportingReply = true
    }

    private func copyResponse() {
        LocalMLXClipboard.copy(message.content)
        copiedResponse = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            copiedResponse = false
        }
    }

    private var moreActions: some View {
        ChatMessageMoreActions(
            message: message,
            hasFinishedReply: hasFinishedReply,
            canBranch: canBranch,
            alternativeModels: canRegenerateWithOtherModel ? availableModels : [],
            onExport: exportReply,
            onBranch: onBranch,
            onRegenerateWithModel: onRegenerateWithModel
        )
    }

    /// Everything the message offers, for right-click, touch and hold, and VoiceOver.
    @ViewBuilder
    private var allActions: some View {
        if !message.content.isEmpty, !isGenerating {
            Button("Copy", systemImage: "doc.on.doc", action: copyResponse)
        }
        if !message.content.isEmpty, !isGenerating {
            Button("Quote in Reply", systemImage: "text.quote", action: onQuote)
        }
        if canRemember {
            Button("Remember This", systemImage: "brain", action: onRemember)
        }
        if canEdit {
            Button("Edit Prompt", systemImage: "pencil", action: onEdit)
        } else if canRegenerate {
            Button("Regenerate Response", systemImage: "arrow.clockwise", action: onRegenerate)
        }
        moreActions
    }
}
