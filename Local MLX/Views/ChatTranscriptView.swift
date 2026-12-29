import SwiftUI

struct ChatTranscriptView: View {
    let messages: [ChatMessage]
    let isGenerating: Bool
    let isThinking: Bool
    let isSearchingWeb: Bool
    let isSummarizing: Bool
    /// The first messages the model only knows through a summary.
    let summarizedMessageCount: Int
    let isBusy: Bool
    let editingMessageID: UUID?
    let activeModelName: String?
    let availableModels: [LocalModel]
    let onEditMessage: (ChatMessage) -> Void
    let onRegenerateMessage: (ChatMessage) -> Void
    let onRegenerateWithModel: (ChatMessage, LocalModel) -> Void
    let onSelectMessageVersion: (UUID, Int) -> Void
    let onContinueReply: (() -> Void)?
    let onBranch: ((ChatMessage) -> Void)?
    let onQuote: ((ChatMessage) -> Void)?
    let onRemember: ((ChatMessage) -> Void)?
    let onFollowUp: ((ChatFollowUp) -> Void)?
    let speechCoordinator: ResponseSpeechCoordinator
    /// The match of "Find in Conversation" to show and highlight.
    let findTarget: ChatFindTarget?
    /// Progress of the prompt prefill, while a reply is being prepared.
    let prefillProgress: Double?

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var typeScale: CGFloat = 1
    @State private var isNearBottom = true
    @State private var rowActions = TranscriptRowActions()

    private var jumpButtonSize: CGFloat { 32 * typeScale }
    @State private var previewArtifactRequest: MarkdownArtifactPreviewRequest?

    init(
        messages: [ChatMessage],
        isGenerating: Bool,
        isThinking: Bool = false,
        isSearchingWeb: Bool = false,
        isSummarizing: Bool = false,
        summarizedMessageCount: Int = 0,
        isBusy: Bool = false,
        editingMessageID: UUID? = nil,
        activeModelName: String? = nil,
        availableModels: [LocalModel] = [],
        onEditMessage: @escaping (ChatMessage) -> Void = { _ in },
        onRegenerateMessage: @escaping (ChatMessage) -> Void = { _ in },
        onRegenerateWithModel: @escaping (ChatMessage, LocalModel) -> Void = { _, _ in },
        onSelectMessageVersion: @escaping (UUID, Int) -> Void = { _, _ in },
        onContinueReply: (() -> Void)? = nil,
        onBranch: ((ChatMessage) -> Void)? = nil,
        onQuote: ((ChatMessage) -> Void)? = nil,
        onRemember: ((ChatMessage) -> Void)? = nil,
        onFollowUp: ((ChatFollowUp) -> Void)? = nil,
        speechCoordinator: ResponseSpeechCoordinator = .shared,
        findTarget: ChatFindTarget? = nil,
        prefillProgress: Double? = nil
    ) {
        self.messages = messages
        self.isGenerating = isGenerating
        self.isThinking = isThinking
        self.isSearchingWeb = isSearchingWeb
        self.isSummarizing = isSummarizing
        self.summarizedMessageCount = summarizedMessageCount
        self.isBusy = isBusy
        self.editingMessageID = editingMessageID
        self.activeModelName = activeModelName
        self.availableModels = availableModels
        self.onEditMessage = onEditMessage
        self.onRegenerateMessage = onRegenerateMessage
        self.onRegenerateWithModel = onRegenerateWithModel
        self.onSelectMessageVersion = onSelectMessageVersion
        self.onContinueReply = onContinueReply
        self.onBranch = onBranch
        self.onQuote = onQuote
        self.onRemember = onRemember
        self.onFollowUp = onFollowUp
        self.speechCoordinator = speechCoordinator
        self.findTarget = findTarget
        self.prefillProgress = prefillProgress
    }

    private var messageSpacing: CGFloat {
        horizontalSizeClass == .compact ? LocalMLXTheme.Spacing.xl : LocalMLXTheme.Spacing.xxl
    }

    /// One pass: replies that directly follow a prompt, the sources of that prompt, and the replies
    /// whose model differs from the one before.
    private static func promptReplies(
        in messages: [ChatMessage],
        activeModelName: String?
    ) -> (
        ids: Set<UUID>,
        namedIDs: Set<UUID>,
        citations: [UUID: [DocumentTextSegment]],
        webSources: [UUID: [WebSource]],
        webQueries: [UUID: String]
    ) {
        var ids: Set<UUID> = []
        var citations: [UUID: [DocumentTextSegment]] = [:]
        var webSources: [UUID: [WebSource]] = [:]
        var webQueries: [UUID: String] = [:]
        var namedIDs: Set<UUID> = []
        var previousModelName: String?
        for reply in messages where reply.role == .assistant {
            let name = reply.modelName ?? activeModelName ?? "Local MLX"
            if name != previousModelName { namedIDs.insert(reply.id) }
            previousModelName = name
        }
        for (prompt, reply) in zip(messages, messages.dropFirst())
        where prompt.role == .user && reply.role == .assistant {
            ids.insert(reply.id)
            citations[reply.id] = prompt.sourceSegments
            webSources[reply.id] = prompt.webSources
            webQueries[reply.id] = prompt.webQuery
        }
        return (ids, namedIDs, citations, webSources, webQueries)
    }

    private func refreshedRowActions() -> TranscriptRowActions {
        rowActions.edit = onEditMessage
        rowActions.regenerate = onRegenerateMessage
        rowActions.regenerateWithModel = onRegenerateWithModel
        rowActions.selectVersion = onSelectMessageVersion
        rowActions.continueReply = onContinueReply ?? {}
        rowActions.branch = onBranch ?? { _ in }
        rowActions.quote = onQuote ?? { _ in }
        rowActions.remember = onRemember ?? { _ in }
        return rowActions
    }

    var body: some View {
        let lastAssistantID = messages.last(where: { $0.role == .assistant })?.id
        let latestStreamingID = isGenerating ? lastAssistantID : nil
        // Rows are compared without their closures, so those reach the latest callbacks through `actions`.
        let actions = refreshedRowActions()
        let (repliesToPrompt, namedReplies, citationsByMessageID, webSourcesByMessageID, webQueriesByMessageID) =
            Self.promptReplies(in: messages, activeModelName: activeModelName)
        // Whole percents, so the row is not redrawn for changes it does not show.
        let prefillPercent = isGenerating ? prefillProgress.map { ($0 * 100).rounded() / 100 } : nil

        let firstUnsummarizedID = summarizedMessageCount > 0 && summarizedMessageCount < messages.count
            ? messages[summarizedMessageCount].id
            : nil

        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: messageSpacing) {
                    ForEach(messages) { message in
                        if message.id == firstUnsummarizedID {
                            Label("The model sees a summary of the messages above.", systemImage: "text.append")
                                .font(LocalMLXTheme.Typography.metadata)
                                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                                .frame(maxWidth: .infinity)
                        }
                        ChatMessageRow(
                            message: message,
                            displayModelName: message.modelName ?? activeModelName ?? "Local MLX",
                            isGenerating: isGenerating && message.id == latestStreamingID,
                            isThinking: isThinking && message.id == latestStreamingID,
                            isSearchingWeb: isSearchingWeb && message.id == latestStreamingID,
                            isSummarizing: isSummarizing && message.id == latestStreamingID,
                            isLatestAssistant: message.id == lastAssistantID,
                            isBeingEdited: message.id == editingMessageID,
                            canEdit: !isGenerating && !isBusy && message.role == .user,
                            canRegenerate: !isGenerating && !isBusy && repliesToPrompt.contains(message.id),
                            canSwitchVersion: !isGenerating && !isBusy,
                            canContinue: onContinueReply != nil && !isGenerating && !isBusy
                                && message.id == messages.last?.id
                                && message.generationMetrics?.hitOutputLimit == true,
                            canBranch: onBranch != nil && !isGenerating && !isBusy && message.role == .assistant,
                            availableModels: availableModels,
                            citations: citationsByMessageID[message.id] ?? [],
                            webSources: webSourcesByMessageID[message.id] ?? [],
                            webQuery: webQueriesByMessageID[message.id],
                            onEdit: { actions.edit(message) },
                            onRegenerate: { actions.regenerate(message) },
                            onRegenerateWithModel: { target in actions.regenerateWithModel(message, target) },
                            onSelectVersion: { index in actions.selectVersion(message.id, index) },
                            onContinue: { actions.continueReply() },
                            onBranch: { actions.branch(message) },
                            onPreviewArtifact: { previewArtifactRequest = $0 },
                            onQuote: { actions.quote(message) },
                            canRemember: onRemember != nil && message.role == .user,
                            onRemember: { actions.remember(message) },
                            isFindMatch: message.id == findTarget?.messageID,
                            showsModelName: namedReplies.contains(message.id),
                            prefillProgress: message.id == latestStreamingID ? prefillPercent : nil
                        )
                        .equatable()
                        .id(message.id)
                    }

                    if let onFollowUp, !isGenerating, !isBusy,
                       messages.last?.role == .assistant, messages.last?.content.isEmpty == false {
                        ChatFollowUpBar(onChoose: onFollowUp)
                            .padding(.top, LocalMLXTheme.Spacing.md - messageSpacing)
                    }

                    Color.clear
                        .frame(height: 1)
                        .id("transcript-bottom")
                }
                .padding(.vertical, 28)
                .frame(maxWidth: ChatStyle.columnWidth)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
            }
            .defaultScrollAnchor(.bottom)
            .scrollIndicators(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .onChange(of: findTarget) { _, target in
                guard let target else { return }
                withAnimation(reduceMotion ? nil : .smooth) {
                    proxy.scrollTo(target.messageID, anchor: .center)
                }
            }
            .onScrollGeometryChange(for: Bool.self) { geometry in
                if geometry.contentSize.height <= geometry.containerSize.height + 1 {
                    return true
                }
                // The toolbar and composer are insets: the visible rect runs under them, the container does not.
                return geometry.visibleRect.maxY >= geometry.contentSize.height + geometry.contentInsets.bottom - 80
            } action: { _, nearBottom in
                isNearBottom = nearBottom
            }
            .overlay(alignment: .bottomTrailing) {
                if !messages.isEmpty && !isNearBottom {
                    Button {
                        withAnimation(reduceMotion ? nil : .smooth) {
                            proxy.scrollTo("transcript-bottom", anchor: .bottom)
                        }
                    } label: {
                        Image(systemName: "arrow.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(LocalMLXTheme.Ink.primary)
                            .frame(width: jumpButtonSize, height: jumpButtonSize)
                            .background(LocalMLXTheme.Surface.card, in: Circle())
                            .overlay {
                                Circle().strokeBorder(LocalMLXTheme.hairline, lineWidth: 1)
                            }
                            .localMLXTouchTarget()
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 20)
                    .padding(.bottom, 10)
                    .help("Scroll to bottom")
                    .accessibilityLabel("Scroll to bottom")
                }
            }
            .sheet(item: $previewArtifactRequest) { request in
                ArtifactPreviewSheet(request: request)
            }
            .alert(
                "Error",
                isPresented: Binding(
                    get: { speechCoordinator.errorMessage != nil },
                    set: { if !$0 { speechCoordinator.dismissError() } }
                )
            ) {
                Button("OK", role: .cancel) {
                    speechCoordinator.dismissError()
                }
            } message: {
                if let errorMessage = speechCoordinator.errorMessage {
                    Text(errorMessage)
                }
            }
        }
    }
}

/// Holds the transcript's latest callbacks for rows that skip re-evaluation.
private final class TranscriptRowActions {
    var edit: (ChatMessage) -> Void = { _ in }
    var regenerate: (ChatMessage) -> Void = { _ in }
    var regenerateWithModel: (ChatMessage, LocalModel) -> Void = { _, _ in }
    var selectVersion: (UUID, Int) -> Void = { _, _ in }
    var continueReply: () -> Void = {}
    var branch: (ChatMessage) -> Void = { _ in }
    var quote: (ChatMessage) -> Void = { _ in }
    var remember: (ChatMessage) -> Void = { _ in }
}
