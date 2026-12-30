import SwiftUI

/// Sample composer, with the readout strip fed by a preview view model.
private struct ComposerPreview: View {
    @State var text = ""
    var attachments: [DocumentAttachment] = []
    var isGenerating = false
    var suggestions: [SlashCommandSuggestion] = []

    var body: some View {
        let model = LocalModel(
            id: UUID(), name: "mlx-community/Qwen3-0.6B-4bit", directoryName: "preview-qwen3",
            importedAt: .now, kind: .text
        )
        let viewModel = LocalChatViewModel(
            previewModel: model,
            messages: [ChatMessage(id: UUID(), role: .user, content: "Summarize this document")]
        )
        ChatComposerCard(
            text: $text,
            attachments: attachments,
            isEnabled: true,
            isGenerating: isGenerating,
            slashSuggestions: suggestions,
            onSend: {},
            footer: {
                ChatComposerContextBar(
                    viewModel: viewModel,
                    settings: GenerationSettingsStore().settings,
                    modelKind: .text,
                    selectedAttachments: attachments,
                    isExtracting: false,
                    onShowInstructions: {},
                    onShowInspector: {},
                    onOpenSkills: nil,
                    onOpenRuntimeSettings: {}
                )
            }
        )
        .padding()
        .frame(width: 720)
        .background(LocalMLXTheme.canvasBackground)
    }

    static var sampleAttachments: [DocumentAttachment] {
        [
            DocumentAttachment(id: UUID(), fileName: "Notes.txt", format: .plainText, segments: [], isTruncated: false),
            DocumentAttachment(id: UUID(), fileName: "Report.pdf", format: .pdf, segments: [], isTruncated: true),
        ]
    }
}

#Preview("Composer, empty") { ComposerPreview() }
#Preview("Composer, empty, dark") { ComposerPreview().preferredColorScheme(.dark) }
#Preview("Composer, text") { ComposerPreview(text: "Summarize this document") }
#Preview("Composer, text, dark") {
    ComposerPreview(text: "Summarize this document").preferredColorScheme(.dark)
}
#Preview("Composer, generating") { ComposerPreview(isGenerating: true) }
#Preview("Composer, generating, dark") { ComposerPreview(isGenerating: true).preferredColorScheme(.dark) }
#Preview("Composer, attachments") { ComposerPreview(attachments: ComposerPreview.sampleAttachments) }
#Preview("Composer, attachments, dark") {
    ComposerPreview(attachments: ComposerPreview.sampleAttachments).preferredColorScheme(.dark)
}
#Preview("Composer, slash list") {
    ComposerPreview(text: "/", suggestions: SlashCommandParser.suggestions(
        for: "/", models: [], activeModelID: nil, skills: [], activeSkillIDs: []
    ))
}
#Preview("Composer, slash list, dark") {
    ComposerPreview(text: "/", suggestions: SlashCommandParser.suggestions(
        for: "/", models: [], activeModelID: nil, skills: [], activeSkillIDs: []
    ))
    .preferredColorScheme(.dark)
}
