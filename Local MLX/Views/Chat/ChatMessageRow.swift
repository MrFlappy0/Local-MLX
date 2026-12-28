import SwiftUI
import UniformTypeIdentifiers

struct ChatMessageRow: View, Equatable {
    @Environment(\.openURL) private var openURL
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

    @State private var selectedCitation: DocumentTextSegment?
    @State private var isReasoningExpanded = false
    @State private var hasUserToggledReasoning = false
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
                RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.medium, style: .continuous)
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
        .onChange(of: isThinking) { _, thinking in
            guard !hasUserToggledReasoning else { return }
            if thinking {
                isReasoningExpanded = true
            } else if !message.content.isEmpty {
                withAnimation(.easeOut(duration: 0.2)) {
                    isReasoningExpanded = false
                }
            }
        }
        .onChange(of: message.content.isEmpty) { _, empty in
            guard !hasUserToggledReasoning, !empty, !isThinking else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                isReasoningExpanded = false
            }
        }
    }

    private var messageContent: some View {
        let extracted = message.role == .assistant
            ? ToolEventCardExtractor.extract(from: message.content)
            : (cleanedText: message.content, cards: [])
        let shouldShowActionBar: Bool = {
            #if os(macOS)
            return isHovered || isLatestAssistant || copiedResponse || message.versionCount > 1
            #else
            return true
            #endif
        }()

        let bubble = VStack(alignment: .leading, spacing: 10) {
            if message.role == .assistant {
                messageHeader
            }

            if message.role == .assistant, let reasoning = message.reasoningContent, !reasoning.isEmpty {
                DisclosureGroup(
                    isExpanded: Binding(
                        get: { isReasoningExpanded },
                        set: { next in
                            hasUserToggledReasoning = true
                            isReasoningExpanded = next
                        }
                    )
                ) {
                    MarkdownMessageView(
                        text: reasoning,
                        isStreaming: isGenerating,
                        onPreviewArtifact: onPreviewArtifact
                    )
                    .foregroundStyle(.secondary)
                    .padding(.top, 6)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isThinking ? "sparkles" : "brain")
                            .foregroundStyle(LocalMLXTheme.accent)
                        Text(isThinking ? "Thinking in progress" : "Reasoning")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(LocalMLXTheme.surface, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.medium, style: .continuous))
            }

            ForEach(extracted.cards) { card in
                DisclosureGroup {
                    Text(card.payload)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                } label: {
                    Label(card.kindTitle, systemImage: card.iconName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(LocalMLXTheme.accent)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(LocalMLXTheme.surface, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.medium, style: .continuous))
            }

            if !extracted.cleanedText.isEmpty {
                if message.role == .assistant {
                    MarkdownMessageView(
                        text: extracted.cleanedText,
                        isStreaming: isGenerating,
                        onPreviewArtifact: onPreviewArtifact
                    )
                } else {
                    Text(extracted.cleanedText)
                        .font(.body)
                        .lineSpacing(4)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else if message.role == .assistant && isGenerating && (message.reasoningContent ?? "").isEmpty && extracted.cards.isEmpty {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text(isSummarizing ? "Summarizing earlier messages…" : isSearchingWeb ? "Searching the web…" : "Generating response")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }

            if let attachments = message.attachments, !attachments.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 7) {
                        ForEach(attachments) { attachment in
                            Label(attachment.fileName, systemImage: "paperclip")
                                .font(.caption)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.background.opacity(0.7), in: Capsule())
                                .help(attachment.fileName)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .foregroundStyle(.secondary)
            }

            if message.role == .assistant, !webSources.isEmpty {
                ChatWebSourcesView(sources: webSources, query: webQuery)
            }

            if let metrics = message.generationMetrics, !isGenerating {
                GenerationMetricsView(metrics: metrics)
            }

            if message.role == .assistant, !isGenerating, !citations.isEmpty {
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(citations) { citation in
                            Button {
                                selectedCitation = citation
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "doc.text.magnifyingglass")
                                        .foregroundStyle(LocalMLXTheme.accent)
                                    Text(citation.source.displayLabel)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Spacer(minLength: 4)
                                    Image(systemName: "arrow.up.right.square")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                .font(.caption)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(LocalMLXTheme.surface, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .help("Show source excerpt")
                            .accessibilityHint("Show source excerpt")
                        }
                    }
                    .padding(.top, 8)
                } label: {
                    Label("Sources", systemImage: "text.book.closed")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            if message.role == .user {
                EmptyView()
            } else if shouldShowActionBar {
                actionBar(editOnly: false)
            } else if canEdit || canRegenerate || (message.role == .assistant && !message.content.isEmpty && !isGenerating) {
                Color.clear.frame(height: 22)
            }
        }
        .padding(.horizontal, message.role == .user ? 16 : 0)
        .padding(.vertical, message.role == .user ? 10 : 0)
        .frame(
            maxWidth: message.role == .user ? ChatStyle.userBubbleMaxWidth : ChatStyle.columnWidth,
            alignment: .leading
        )
        .background(
            message.role == .user ? ChatStyle.userBubbleFill : Color.clear,
            in: RoundedRectangle(cornerRadius: ChatStyle.userBubbleCornerRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: ChatStyle.userBubbleCornerRadius, style: .continuous)
                .strokeBorder(
                    isBeingEdited
                        ? LocalMLXTheme.accent
                        : Color.clear,
                    lineWidth: 1.5
                )
        }
        .sheet(item: $selectedCitation) { citation in
            DocumentCitationDetailSheet(segment: citation)
        }

        return VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 2) {
            bubble
                #if os(macOS)
                .onTapGesture(count: 2) {
                    if message.role == .user, canEdit { onEdit() }
                }
                #endif
                .contextMenu { allActions }
                .accessibilityActions { allActions }
            if message.role == .user, canEdit {
                actionBar(editOnly: true)
                    .opacity(shouldShowActionBar ? 1 : 0)
            }
        }
    }

    @ViewBuilder
    private func actionBar(editOnly: Bool) -> some View {
        if editOnly {
            Button(action: onEdit) {
                Label("Edit Prompt", systemImage: "pencil")
                    .labelStyle(.iconOnly)
                    .localMLXTouchTarget()
            }
            .buttonStyle(.borderless)
            .font(.caption)
            .foregroundStyle(.secondary)
            .help("Edit this question and branch the conversation from here.")
            .accessibilityHint("Edit this question and branch the conversation from here.")
        } else if canEdit || canRegenerate || (message.role == .assistant && !message.content.isEmpty && !isGenerating) {
            LocalMLXFlowLayout(spacing: actionSpacing, lineSpacing: 6) {
                if message.role == .assistant, message.versionCount > 1, canSwitchVersion {
                    HStack(spacing: 4) {
                        let currentIdx = (message.activeVersionIndex ?? (message.versionCount - 1))
                        Button {
                            onSelectVersion(max(currentIdx - 1, 0))
                        } label: {
                            Image(systemName: "chevron.backward")
                                .font(.caption2.weight(.semibold))
                                .localMLXTouchTarget()
                        }
                        .buttonStyle(.borderless)
                        .disabled(currentIdx <= 0)
                        .accessibilityLabel("Previous response version")

                        Text("\(message.currentVersionNumber)/\(message.versionCount)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)

                        Button {
                            onSelectVersion(min(currentIdx + 1, message.versionCount - 1))
                        } label: {
                            Image(systemName: "chevron.forward")
                                .font(.caption2.weight(.semibold))
                                .localMLXTouchTarget()
                        }
                        .buttonStyle(.borderless)
                        .disabled(currentIdx >= message.versionCount - 1)
                        .accessibilityLabel("Next response version")
                        .accessibilityHint("Show the next version of this response")
                    }
                    #if os(macOS)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    #endif
                    .background(LocalMLXTheme.subtleFill, in: Capsule())
                }

                if hasFinishedReply {
                    Button(action: copyResponse) {
                        Label(
                            copiedResponse ? "Copied" : "Copy",
                            systemImage: copiedResponse ? "checkmark" : "doc.on.doc"
                        )
                        .labelStyle(.iconOnly)
                        .localMLXTouchTarget()
                    }
                    .buttonStyle(.borderless)
                    .help(copiedResponse ? "Copied" : "Copy Response")
                    .accessibilityLabel(copiedResponse ? "Copied" : "Copy Response")
                    .foregroundStyle(copiedResponse ? LocalMLXTheme.accent : .secondary)
                }

                if canContinue {
                    Button(action: onContinue) {
                        Label("Continue Reply", systemImage: "arrow.forward.to.line")
                            .localMLXTouchTarget()
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(LocalMLXTheme.accent)
                    .help("This reply reached the maximum output length.")
                    .accessibilityHint("This reply reached the maximum output length.")
                }

                if canEdit {
                    Button(action: onEdit) {
                        Label("Edit Prompt", systemImage: "pencil")
                            .labelStyle(.iconOnly)
                            .localMLXTouchTarget()
                    }
                    .buttonStyle(.borderless)
                    .help("Edit this question and branch the conversation from here.")
                    .accessibilityHint("Edit this question and branch the conversation from here.")
                } else if canRegenerate {
                    Button(action: onRegenerate) {
                        Label("Regenerate Response", systemImage: "arrow.clockwise")
                            .labelStyle(.iconOnly)
                            .localMLXTouchTarget()
                    }
                    .buttonStyle(.borderless)
                    .help("Regenerate this response.")
                    .accessibilityHint("Regenerate this response.")
                }

                if hasFinishedReply {
                    ResponseSpeechPlaybackControls(text: message.content)
                }

                if hasMoreActions {
                    Menu {
                        moreActions
                    } label: {
                        Label("More Actions", systemImage: "ellipsis")
                            .labelStyle(.iconOnly)
                            .localMLXTouchTarget()
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("More Actions")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.top, 2)
            // The first touch target is wider than its icon: keep the icon on the text's edge.
            .padding(.leading, showsVersionSelector ? 0 : actionInset)
        }
    }

    private var showsVersionSelector: Bool {
        message.role == .assistant && message.versionCount > 1 && canSwitchVersion
    }

    #if os(iOS)
    // The 44 pt targets already space the icons.
    private var actionSpacing: CGFloat { 0 }
    private var actionInset: CGFloat { -14 }
    #else
    private var actionSpacing: CGFloat { 12 }
    private var actionInset: CGFloat { 0 }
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

    /// The less frequent actions, behind "…".
    @ViewBuilder
    private var moreActions: some View {
        if hasFinishedReply {
            ShareLink(item: message.content) {
                Label("Share Response", systemImage: "square.and.arrow.up")
            }
            Button("Export as PDF", systemImage: "doc.richtext") { exportReply(as: .pdf) }
            Button("Export as Word", systemImage: "doc.text") { exportReply(as: .word) }
            Button("Report a Problem", systemImage: "exclamationmark.bubble") { openURL(ContentPolicy.reportURL) }
        }
        if canBranch, !message.content.isEmpty {
            Button("Branch in New Chat", systemImage: "arrow.triangle.branch", action: onBranch)
        }
        if canRegenerateWithOtherModel {
            Menu("Try with…", systemImage: "arrow.triangle.2.circlepath") {
                ForEach(availableModels) { candidate in
                    Button(candidate.name) { onRegenerateWithModel(candidate) }
                }
            }
        }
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

    /// A quiet model attribution above the reply, in place of an avatar badge.
    private var messageHeader: some View {
        HStack(spacing: 7) {
            ModelFamilyIcon(repositoryID: displayModelName, size: 18)
            Text(ContentPolicy.shortModelName(displayModelName, dropsChatSuffix: false))
                .font(LocalMLXTheme.Typography.metadata.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        // The full name keeps the quantization, which tells two builds apart.
        .help(displayModelName)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Model: \(displayModelName)"))
    }
}

struct DocumentCitationDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let segment: DocumentTextSegment

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label(segment.source.displayLabel, systemImage: "doc.text.magnifyingglass")
                        .font(.headline)
                        .textSelection(.enabled)
                    Text("This excerpt is stored locally. The original file is not copied into Local MLX.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Text(segment.text)
                        .font(.body)
                        .lineSpacing(4)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(24)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .localizedNavigationTitle("Source Excerpt")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
#if os(macOS)
        .frame(minWidth: 440, minHeight: 340)
#endif
    }
}
