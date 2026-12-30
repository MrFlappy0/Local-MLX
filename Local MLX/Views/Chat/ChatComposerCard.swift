import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct ChatComposerCard<Leading: View, Trailing: View, Footer: View>: View {
    @Binding var text: String
    let attachments: [DocumentAttachment]
    let isEnabled: Bool
    let isGenerating: Bool
    let slashSuggestions: [SlashCommandSuggestion]
    let focusTrigger: Int
    let onSend: () -> Void
    let onStop: () -> Void
    let isEditing: Bool
    let onChoosePrompt: (String) -> Void
    let onCancelEdit: () -> Void
    let onPickDocuments: ([URL]) -> Void
    let onRemoveAttachment: (UUID) -> Void
    let onImportFailure: (String) -> Void
    let onVoiceInput: ((Binding<String>) -> Void)?
    let isVoiceInputActive: Bool
    let onActivity: () -> Void
    let onPickImages: ([ChatImageSource]) -> Void
    let isImportingImages: Bool
    let onCancelImageImport: () -> Void
    /// Offers Document Workspaces in the add menu when set.
    let onUseWorkspace: (([DocumentAttachment], String) -> Void)?
    /// Offers audio transcription in the add menu when set.
    let onAddTranscript: ((DocumentAttachment) -> Void)?
    /// Takes the place of Send while there is nothing to send.
    let onVoiceConversation: (() -> Void)?
    /// The person's own prompts, with placeholders filled in when one is chosen.
    var savedPrompts: [CustomSystemPrompt] = []
    var onSavePrompt: ((String) -> Void)?
    /// Called for Up Arrow in an empty field, to edit the previous prompt.
    let onEditPrevious: () -> Void
    private let leadingAccessory: Leading
    private let trailingAccessory: Trailing
    private let footer: Footer

    @Environment(\.locale) var locale
    @FocusState var isMessageFieldFocused: Bool
    @State var isAttachmentImporterPresented = false
    @State var selectedSuggestionIndex = 0
    @State var isCommandPopupDismissed = false
    @State private var isDropTargeted = false
    /// The voice button takes the place of Stop: a late click on Stop must not start the microphone.
    @State var isStopJustReplaced = false
    @State var isPhotosPickerPresented = false
    @State var photoSelection: [PhotosPickerItem] = []
    @State var isWorkspacePresented = false
    @State var isTranscriptionPresented = false
    #if os(iOS)
    @State var isCameraPresented = false
    @State var isCameraAccessAlertPresented = false
    @State var isScannerPresented = false
    /// Words the camera access alert for what was asked.
    @State var isCameraNeededForScan = false
    @Environment(\.openURL) var openURL
    #endif

    init(
        text: Binding<String>,
        attachments: [DocumentAttachment] = [],
        isEnabled: Bool,
        isGenerating: Bool = false,
        slashSuggestions: [SlashCommandSuggestion] = [],
        focusTrigger: Int = 0,
        onSend: @escaping () -> Void,
        onStop: @escaping () -> Void = {},
        isEditing: Bool = false,
        onChoosePrompt: @escaping (String) -> Void = { _ in },
        savedPrompts: [CustomSystemPrompt] = [],
        onSavePrompt: ((String) -> Void)? = nil,
        onCancelEdit: @escaping () -> Void = {},
        onPickDocuments: @escaping ([URL]) -> Void = { _ in },
        onRemoveAttachment: @escaping (UUID) -> Void = { _ in },
        onImportFailure: @escaping (String) -> Void = { _ in },
        onVoiceInput: ((Binding<String>) -> Void)? = nil,
        isVoiceInputActive: Bool = false,
        onActivity: @escaping () -> Void = {},
        onPickImages: @escaping ([ChatImageSource]) -> Void = { _ in },
        isImportingImages: Bool = false,
        onCancelImageImport: @escaping () -> Void = {},
        onUseWorkspace: (([DocumentAttachment], String) -> Void)? = nil,
        onAddTranscript: ((DocumentAttachment) -> Void)? = nil,
        onVoiceConversation: (() -> Void)? = nil,
        onEditPrevious: @escaping () -> Void = {},
        @ViewBuilder leadingAccessory: () -> Leading = { EmptyView() },
        @ViewBuilder trailingAccessory: () -> Trailing = { EmptyView() },
        @ViewBuilder footer: () -> Footer = { EmptyView() }
    ) {
        self._text = text
        self.attachments = attachments
        self.isEnabled = isEnabled
        self.isGenerating = isGenerating
        self.slashSuggestions = slashSuggestions
        self.focusTrigger = focusTrigger
        self.onSend = onSend
        self.onStop = onStop
        self.isEditing = isEditing
        self.onChoosePrompt = onChoosePrompt
        self.savedPrompts = savedPrompts
        self.onSavePrompt = onSavePrompt
        self.onCancelEdit = onCancelEdit
        self.onPickDocuments = onPickDocuments
        self.onRemoveAttachment = onRemoveAttachment
        self.onImportFailure = onImportFailure
        self.onVoiceInput = onVoiceInput
        self.isVoiceInputActive = isVoiceInputActive
        self.onActivity = onActivity
        self.onPickImages = onPickImages
        self.isImportingImages = isImportingImages
        self.onCancelImageImport = onCancelImageImport
        self.onUseWorkspace = onUseWorkspace
        self.onAddTranscript = onAddTranscript
        self.onVoiceConversation = onVoiceConversation
        self.onEditPrevious = onEditPrevious
        self.leadingAccessory = leadingAccessory()
        self.trailingAccessory = trailingAccessory()
        self.footer = footer()
    }

    var canSend: Bool {
        isEnabled && !isGenerating && !isVoiceInputActive && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var offersVoiceConversation: Bool {
        onVoiceConversation != nil && isEnabled && !isEditing && !isVoiceInputActive
            && attachments.isEmpty && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var remainingAttachmentSlots: Int {
        max(ChatImageSource.maximumAttachments - attachments.count, 0)
    }

    /// Tighter on iPhone: the 44 pt targets already leave room around the symbols.
    private var controlSpacing: CGFloat {
        #if os(iOS)
        return 2
        #else
        return 4
        #endif
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: ChatStyle.composerCornerRadius, style: .continuous)
    }

    var body: some View {
        presentations(
            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
                if isCommandPopupVisible {
                    SlashSuggestionsList(
                        suggestions: slashSuggestions,
                        activeIndex: activeSuggestionIndex
                    ) { suggestion in
                        completeSuggestion(suggestion, forceInsertOnly: false)
                    }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }

                // One solid card to write in, resting on the strip that reads out the conversation.
                VStack(spacing: 0) {
                    card
                    footer
                }
                .background {
                    shape.fill(LocalMLXTheme.Surface.well)
                        .strokeBorder(LocalMLXTheme.hairline, lineWidth: 1)
                        .shadow(color: LocalMLXTheme.cardShadow, radius: 16, y: 6)
                }
            }
            .frame(maxWidth: .infinity)
        )
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            if isEditing {
                HStack(spacing: LocalMLXTheme.Spacing.sm) {
                    Image(systemName: "pencil.line")
                        .foregroundStyle(LocalMLXTheme.accent)
                        .accessibilityHidden(true)
                    Text("Edit Prompt")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Button(action: onCancelEdit) {
                        Label("Cancel", systemImage: "xmark")
                    }
                    .buttonStyle(.gaugeIcon)
                    .accessibilityLabel("Cancel Editing Prompt")
                }
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
            }

            if isImportingImages {
                HStack(spacing: LocalMLXTheme.Spacing.sm) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Preparing Images…")
                        .font(.caption)
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    Spacer()
                    Button(action: onCancelImageImport) {
                        Text("Cancel")
                    }
                    .buttonStyle(.gaugeChip)
                    .accessibilityLabel("Cancel Image Import")
                }
            }

            if !attachments.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: LocalMLXTheme.Spacing.sm) {
                        ForEach(attachments) { attachment in
                            ComposerAttachmentChip(attachment: attachment, isEnabled: isEnabled) {
                                onRemoveAttachment(attachment.id)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }

            messageField

            HStack(spacing: controlSpacing) {
                addMenu

                leadingAccessory

                Spacer(minLength: LocalMLXTheme.Spacing.xs)

                // The model name takes the free room before the space beside it does.
                trailingAccessory
                    .layoutPriority(1)

                actionButtons
            }
            // The first symbol sits under the text it belongs to.
            .padding(.leading, -LocalMLXTheme.Spacing.xs)
        }
        .padding(.horizontal, LocalMLXTheme.Spacing.lg)
        .padding(.vertical, LocalMLXTheme.Spacing.md)
        .background(LocalMLXTheme.Surface.card, in: shape)
        .overlay {
            if isDropTargeted {
                shape.strokeBorder(LocalMLXTheme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            } else {
                shape.strokeBorder(
                    isMessageFieldFocused ? LocalMLXTheme.accentOutline : LocalMLXTheme.hairline,
                    lineWidth: 1
                )
                .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL, .image, .pdf, .plainText], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
        }
    }
}
