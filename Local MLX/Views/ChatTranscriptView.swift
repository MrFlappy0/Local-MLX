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
    let speechCoordinator: ResponseSpeechCoordinator

    @ScaledMetric(relativeTo: .body) private var typeScale: CGFloat = 1
    @State private var isNearBottom = true

    private var jumpButtonSize: CGFloat { 32 * typeScale }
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
        onSelectMessageVersion: @escaping (UUID, Int) -> Void = { _, _ in },
        speechCoordinator: ResponseSpeechCoordinator = .shared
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
        self.speechCoordinator = speechCoordinator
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
                        ChatMessageRow(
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
                            .frame(width: jumpButtonSize, height: jumpButtonSize)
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
