import SwiftUI

struct ChatTranscriptView: View {
    let messages: [ChatMessage]
    let isGenerating: Bool
    let isThinking: Bool
    let isBusy: Bool
    let editingMessageID: UUID?
    let activeModelName: String?
    let availableModels: [LocalModel]
    let onEditMessage: (ChatMessage) -> Void
    let onRegenerateMessage: (ChatMessage) -> Void
    let onRegenerateWithModel: (ChatMessage, LocalModel) -> Void
    let onSelectMessageVersion: (UUID, Int) -> Void

    @State private var isNearBottom = true
    @State private var previewArtifactRequest: MarkdownArtifactPreviewRequest?

    init(
        messages: [ChatMessage],
        isGenerating: Bool,
        isThinking: Bool = false,
        isBusy: Bool = false,
        editingMessageID: UUID? = nil,
        activeModelName: String? = nil,
        availableModels: [LocalModel] = [],
        onEditMessage: @escaping (ChatMessage) -> Void = { _ in },
        onRegenerateMessage: @escaping (ChatMessage) -> Void = { _ in },
        onRegenerateWithModel: @escaping (ChatMessage, LocalModel) -> Void = { _, _ in },
        onSelectMessageVersion: @escaping (UUID, Int) -> Void = { _, _ in }
    ) {
        self.messages = messages
        self.isGenerating = isGenerating
        self.isThinking = isThinking
        self.isBusy = isBusy
        self.editingMessageID = editingMessageID
        self.activeModelName = activeModelName
        self.availableModels = availableModels
        self.onEditMessage = onEditMessage
        self.onRegenerateMessage = onRegenerateMessage
        self.onRegenerateWithModel = onRegenerateWithModel
        self.onSelectMessageVersion = onSelectMessageVersion
    }

    var body: some View {
        let lastAssistantID = messages.last(where: { $0.role == .assistant })?.id
        let latestStreamingID = isGenerating ? lastAssistantID : nil
        let citationPairs: [(UUID, [DocumentTextSegment])] = messages.enumerated().compactMap { index, message in
            guard message.role == .assistant,
                  index > 0,
                  messages[index - 1].role == .user,
                  let sourceSegments = messages[index - 1].sourceSegments
            else { return nil }
            return (message.id, sourceSegments)
        }
        let citationsByMessageID = Dictionary(uniqueKeysWithValues: citationPairs)
        let regeneratableAssistantIDs: Set<UUID> = Set(
            messages.enumerated().compactMap { index, message in
                guard !isGenerating,
                      !isBusy,
                      message.role == .assistant,
                      index > 0,
                      messages[index - 1].role == .user
                else { return nil }
                return message.id
            }
        )

        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 28) {
                    ForEach(messages) { message in
                        ChatMessageBubble(
                            message: message,
                            displayModelName: message.modelName ?? activeModelName ?? "Local MLX",
                            isGenerating: isGenerating && message.id == latestStreamingID,
                            isThinking: isThinking && message.id == latestStreamingID,
                            isLatestAssistant: message.id == lastAssistantID,
                            isBeingEdited: message.id == editingMessageID,
                            canEdit: !isGenerating && !isBusy && message.role == .user,
                            canRegenerate: regeneratableAssistantIDs.contains(message.id),
                            canSwitchVersion: !isGenerating && !isBusy,
                            availableModels: availableModels,
                            citations: citationsByMessageID[message.id] ?? [],
                            onEdit: { onEditMessage(message) },
                            onRegenerate: { onRegenerateMessage(message) },
                            onRegenerateWithModel: { target in onRegenerateWithModel(message, target) },
                            onSelectVersion: { index in onSelectMessageVersion(message.id, index) },
                            onPreviewArtifact: { previewArtifactRequest = $0 }
                        )
                        .id(message.id)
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
            .onScrollGeometryChange(for: Bool.self) { geometry in
                if geometry.contentSize.height <= geometry.containerSize.height + 1 {
                    return true
                }
                let maxOffsetY = max(0, geometry.contentSize.height - geometry.containerSize.height)
                return geometry.contentOffset.y >= maxOffsetY - 80
            } action: { _, nearBottom in
                isNearBottom = nearBottom
            }
            .overlay(alignment: .bottomTrailing) {
                if !messages.isEmpty && !isNearBottom {
                    Button {
                        withAnimation(.smooth) {
                            proxy.scrollTo("transcript-bottom", anchor: .bottom)
                        }
                    } label: {
                        Image(systemName: "arrow.down")
                            .font(.caption.weight(.semibold))
                            .frame(width: 32, height: 32)
                            .background(LocalMLXTheme.cardBackground, in: Circle())
                            .overlay {
                                Circle().strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
                            }
                            .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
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
                    get: { ResponseSpeechCoordinator.shared.errorMessage != nil },
                    set: { if !$0 { ResponseSpeechCoordinator.shared.dismissError() } }
                )
            ) {
                Button("OK", role: .cancel) {
                    ResponseSpeechCoordinator.shared.dismissError()
                }
            } message: {
                if let errorMessage = ResponseSpeechCoordinator.shared.errorMessage {
                    Text(errorMessage)
                }
            }
        }
    }
}

private struct ChatMessageBubble: View {
    let message: ChatMessage
    let displayModelName: String
    let isGenerating: Bool
    let isThinking: Bool
    let isLatestAssistant: Bool
    let isBeingEdited: Bool
    let canEdit: Bool
    let canRegenerate: Bool
    let canSwitchVersion: Bool
    let availableModels: [LocalModel]
    let citations: [DocumentTextSegment]
    let onEdit: () -> Void
    let onRegenerate: () -> Void
    let onRegenerateWithModel: (LocalModel) -> Void
    let onSelectVersion: (Int) -> Void
    let onPreviewArtifact: (MarkdownArtifactPreviewRequest) -> Void

    @State private var selectedCitation: DocumentTextSegment?
    @State private var isReasoningExpanded = false
    @State private var hasUserToggledReasoning = false
    @State private var isHovered = false
    @State private var copiedResponse = false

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

        return VStack(alignment: .leading, spacing: 10) {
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
                .localMLXSurface(cornerRadius: 12)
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
                .localMLXSurface(cornerRadius: 12)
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
                    Text("Generating response")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Generating response")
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
                                    Text(citation.source.label)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Spacer(minLength: 4)
                                    Image(systemName: "arrow.up.right.square")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                                .font(.caption)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(LocalMLXTheme.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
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

            if shouldShowActionBar {
                actionBar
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
                        : (message.role == .user ? LocalMLXTheme.outline : Color.clear),
                    lineWidth: isBeingEdited ? 1.5 : 1
                )
        }
        .sheet(item: $selectedCitation) { citation in
            DocumentCitationDetailSheet(segment: citation)
        }
    }

    @ViewBuilder
    private var actionBar: some View {
        if canEdit || canRegenerate || (message.role == .assistant && !message.content.isEmpty && !isGenerating) {
            LocalMLXFlowLayout(spacing: 12, lineSpacing: 6) {
                if message.role == .assistant, message.versionCount > 1, canSwitchVersion {
                    HStack(spacing: 4) {
                        let currentIdx = (message.activeVersionIndex ?? (message.versionCount - 1))
                        Button {
                            onSelectVersion(max(currentIdx - 1, 0))
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.caption2.weight(.semibold))
                                #if os(iOS)
                                .frame(minWidth: 32, minHeight: 32)
                                #endif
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
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                #if os(iOS)
                                .frame(minWidth: 32, minHeight: 32)
                                #endif
                        }
                        .buttonStyle(.borderless)
                        .disabled(currentIdx >= message.versionCount - 1)
                        .accessibilityLabel("Next response version")
                        .accessibilityHint("Show the next version of this response")
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(LocalMLXTheme.subtleFill, in: Capsule())
                }

                if message.role == .assistant, !message.content.isEmpty, !isGenerating {
                    Button {
                        LocalMLXClipboard.copy(message.content)
                        copiedResponse = true
                        Task { @MainActor in
                            try? await Task.sleep(for: .seconds(1.5))
                            copiedResponse = false
                        }
                    } label: {
                        Label(
                            copiedResponse ? "Copied" : "Copy",
                            systemImage: copiedResponse ? "checkmark" : "doc.on.doc"
                        )
                        #if os(iOS)
                        .frame(minHeight: 44)
                        #endif
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(copiedResponse ? LocalMLXTheme.accent : .secondary)
                }

                if canEdit {
                    Button(action: onEdit) {
                        Label("Edit Prompt", systemImage: "pencil")
                            #if os(iOS)
                            .frame(minHeight: 44)
                            #endif
                    }
                    .buttonStyle(.borderless)
                    .help("Edit this question and branch the conversation from here.")
                    .accessibilityHint("Edit this question and branch the conversation from here.")
                } else if canRegenerate {
                    Button(action: onRegenerate) {
                        Label("Regenerate Response", systemImage: "arrow.clockwise")
                            #if os(iOS)
                            .frame(minHeight: 44)
                            #endif
                    }
                    .buttonStyle(.borderless)
                    .help("Regenerate this response.")
                    .accessibilityHint("Regenerate this response.")

                    if availableModels.count > 1 {
                        Menu {
                            ForEach(availableModels) { candidate in
                                Button(candidate.name) {
                                    onRegenerateWithModel(candidate)
                                }
                            }
                        } label: {
                            Label("Try with…", systemImage: "arrow.triangle.2.circlepath")
                                #if os(iOS)
                                .frame(minHeight: 44)
                                #endif
                        }
                        .menuStyle(.borderlessButton)
                        .help("Regenerate this response using another local model.")
                    }
                }

                if message.role == .assistant, !message.content.isEmpty, !isGenerating {
                    ResponseSpeechPlaybackControls(text: message.content)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.top, 2)
        }
    }

    private var messageHeader: some View {
        HStack(spacing: 8) {
            Image(systemName: "cpu.fill")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(LocalMLXTheme.accent)
                .frame(width: 24, height: 24)
                .background(LocalMLXTheme.accentWash, in: Circle())

            Text(displayModelName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct DocumentCitationDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let segment: DocumentTextSegment

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label(segment.source.label, systemImage: "doc.text.magnifyingglass")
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
            .navigationTitle("Source Excerpt")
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
