import SwiftUI

/// Sample data for the states of the chat page. Nothing here ships to the reader.
private enum ChatStateSample {
    static let modelName = "mlx-community/Qwen3-8B-4bit"

    static let longReply = """
    ## Unified memory

    The CPU and the GPU read the **same** memory, so weights are loaded once.

    - No copy between two pools
    - One budget for the model and its context

    ```swift
    let session = ChatSession(model)
    let reply = try await session.respond(to: prompt)
    print(reply)
    ```

    | Precision | Size |
    | --- | ---: |
    | 4-bit | 4.7 GB |
    | 8-bit | 8.5 GB |

    > A smaller model often answers faster.
    """

    static var longConversation: [ChatMessage] {
        [
            ChatMessage(id: UUID(), role: .user, content: "How does unified memory help?"),
            ChatMessage(
                id: UUID(), role: .assistant, content: longReply,
                generationMetrics: GenerationMetrics(
                    timeToFirstToken: 0.4, generatedTokenCount: 212, generationDuration: 4.4, tokenCountSource: .model
                ),
                modelName: modelName
            ),
        ]
    }

    static var sourcedConversation: [ChatMessage] {
        var prompt = ChatMessage(id: UUID(), role: .user, content: "What is MLX?")
        prompt.webQuery = "MLX Apple machine learning"
        prompt.webSources = [
            WebSource(title: "MLX", url: URL(string: "https://example.com/mlx")!, snippet: "An array framework.", reading: .page)
        ]
        var reply = ChatMessage(id: UUID(), role: .assistant, content: "MLX is an array framework [1].", modelName: modelName)
        reply.reasoningContent = "The question is about the framework."
        return [prompt, reply]
    }

    static var thinkingConversation: [ChatMessage] {
        var reply = ChatMessage(id: UUID(), role: .assistant, content: "", modelName: modelName)
        reply.reasoningContent = "Comparing the two options."
        return [ChatMessage(id: UUID(), role: .user, content: "Which one should I pick?"), reply]
    }
}

private struct ChatLoadingPreview: View {
    var body: some View {
        VStack(spacing: LocalMLXTheme.Spacing.sm) {
            ChatModelLoadingBanner(
                progress: .init(modelName: ChatStateSample.modelName, phase: .warmingUp, isCancellable: true),
                onCancel: {}
            )
            ChatModelLoadErrorBanner(message: "Not enough memory.", onRetry: {}, onOpenModels: {}, onDismiss: {})
            ChatMissingModelBanner(
                originalName: ChatStateSample.modelName, selectedModel: nil, models: [],
                onSelectModel: { _ in }, onFindModel: {}
            )
            Spacer()
        }
        .padding()
    }
}

private struct ChatEmptyPreview: View {
    var body: some View {
        VStack(spacing: LocalMLXTheme.Spacing.lg) {
            ChatHomeHero()
            ChatSuggestionChips(onChoosePrompt: { _ in }, onShowSlashHelp: {})
        }
        .padding(.bottom)
    }
}

private struct ChatNoModelPreview: View {
    var body: some View {
        ChatModelChoiceCard(
            appleAvailability: .deviceNotEligible,
            installedModels: [],
            recommendations: DeviceModelRecommendations.models(),
            isHighlighted: false,
            onSelectModel: { _ in },
            onBrowseModels: {}
        )
    }
}

/// The same state at desktop and phone size, in light and dark.
private struct ChatStateSizes<Content: View>: View {
    let width: CGFloat
    let colorScheme: ColorScheme
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .frame(width: width, height: width > 500 ? 640 : 760)
            .background(LocalMLXTheme.canvasBackground)
            .environment(\.colorScheme, colorScheme)
            .preferredColorScheme(colorScheme)
    }
}

#Preview("Long Reply") {
    ChatStateSizes(width: 920, colorScheme: .light) {
        ChatTranscriptView(messages: ChatStateSample.longConversation, isGenerating: false)
    }
}

#Preview("Long Reply, Compact Dark") {
    ChatStateSizes(width: 390, colorScheme: .dark) {
        ChatTranscriptView(messages: ChatStateSample.longConversation, isGenerating: false)
    }
}

#Preview("Reasoning and Web Sources") {
    ChatStateSizes(width: 920, colorScheme: .dark) {
        ChatTranscriptView(messages: ChatStateSample.sourcedConversation, isGenerating: false)
    }
}

#Preview("Reasoning and Web Sources, Compact") {
    ChatStateSizes(width: 390, colorScheme: .light) {
        ChatTranscriptView(messages: ChatStateSample.sourcedConversation, isGenerating: false)
    }
}

#Preview("Thinking") {
    ChatStateSizes(width: 920, colorScheme: .light) {
        ChatTranscriptView(messages: ChatStateSample.thinkingConversation, isGenerating: true, isThinking: true)
    }
}

#Preview("Thinking, Compact Dark") {
    ChatStateSizes(width: 390, colorScheme: .dark) {
        ChatTranscriptView(messages: ChatStateSample.thinkingConversation, isGenerating: true, isThinking: true)
    }
}

#Preview("Loading and Errors") {
    ChatStateSizes(width: 920, colorScheme: .light) { ChatLoadingPreview() }
}

#Preview("Loading and Errors, Compact Dark") {
    ChatStateSizes(width: 390, colorScheme: .dark) { ChatLoadingPreview() }
}

#Preview("Empty") {
    ChatStateSizes(width: 920, colorScheme: .dark) { ChatEmptyPreview() }
}

#Preview("Empty, Compact") {
    ChatStateSizes(width: 390, colorScheme: .light) { ChatEmptyPreview() }
}

#Preview("No Model") {
    ChatStateSizes(width: 920, colorScheme: .light) { ChatNoModelPreview() }
}

#Preview("No Model, Compact Dark") {
    ChatStateSizes(width: 390, colorScheme: .dark) { ChatNoModelPreview() }
}
