import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct ChatComposerCard<Leading: View, Trailing: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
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

    @Environment(\.locale) var locale
    @FocusState private var isMessageFieldFocused: Bool
    @State private var isAttachmentImporterPresented = false
    @State private var selectedSuggestionIndex = 0
    @State private var isCommandPopupDismissed = false
    @State private var isDropTargeted = false
    /// The voice button takes the place of Stop: a late click on Stop must not start the microphone.
    @State private var isStopJustReplaced = false
    @State private var isPhotosPickerPresented = false
    @State private var photoSelection: [PhotosPickerItem] = []
    @State private var isWorkspacePresented = false
    @State private var isTranscriptionPresented = false
    #if os(iOS)
    @State private var isCameraPresented = false
    @State private var isCameraAccessAlertPresented = false
    @Environment(\.openURL) private var openURL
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
        @ViewBuilder trailingAccessory: () -> Trailing = { EmptyView() }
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
    }

    private var canSend: Bool {
        isEnabled && !isGenerating && !isVoiceInputActive && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var offersVoiceConversation: Bool {
        onVoiceConversation != nil && isEnabled && !isEditing && !isVoiceInputActive
            && attachments.isEmpty && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var remainingAttachmentSlots: Int {
        max(ChatImageSource.maximumAttachments - attachments.count, 0)
    }

    private var isCommandPopupVisible: Bool {
        isEnabled && !isCommandPopupDismissed && !slashSuggestions.isEmpty
    }

    private var activeSuggestionIndex: Int {
        guard !slashSuggestions.isEmpty else { return 0 }
        return min(max(selectedSuggestionIndex, 0), slashSuggestions.count - 1)
    }

    @ScaledMetric(relativeTo: .body) private var typeScale: CGFloat = 1

    private var iconButtonSize: CGFloat {
        #if os(iOS)
        let base: CGFloat = 40
        #else
        let base: CGFloat = 34
        #endif
        // Capped so large text sizes leave room for the message field.
        return min(base * typeScale, 52)
    }

    /// Tighter on iPhone: the 44 pt targets already leave room around the circles.
    private var controlSpacing: CGFloat {
        #if os(iOS)
        return 2
        #else
        return 6
        #endif
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isCommandPopupVisible {
                SlashSuggestionsList(
                    suggestions: slashSuggestions,
                    activeIndex: activeSuggestionIndex
                ) { suggestion in
                    completeSuggestion(suggestion, forceInsertOnly: false)
                }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            VStack(alignment: .leading, spacing: 8) {
                if isEditing {
                    HStack(spacing: 8) {
                        Image(systemName: "pencil.line")
                            .foregroundStyle(LocalMLXTheme.accent)
                        Text("Edit Prompt")
                            .font(.caption.weight(.semibold))
                        Spacer()
                        Button(action: onCancelEdit) {
                            Label("Cancel", systemImage: "xmark")
                                .localMLXTouchTarget()
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                        .accessibilityLabel("Cancel Editing Prompt")
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                }

                if isImportingImages {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Preparing Images…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(action: onCancelImageImport) {
                            Text("Cancel")
                                .localMLXTouchTarget()
                        }
                            .buttonStyle(.borderless)
                            .controlSize(.small)
                            .accessibilityLabel("Cancel Image Import")
                    }
                    .padding(.horizontal, 4)
                }

                if !attachments.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 7) {
                            ForEach(attachments) { attachment in
                                attachmentChip(for: attachment)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .scrollIndicators(.hidden)
                }

                TextField("Ask Local MLX anything", text: $text, axis: .vertical)
                    // One line on iPhone, so the empty field leaves room for the chat.
                    .lineLimit((horizontalSizeClass == .compact ? 1 : 2)...8)
                    .textFieldStyle(.plain)
                    .focused($isMessageFieldFocused)
                    .disabled(!isEnabled)
                    .submitLabel(.send)
                    .onSubmit {
                        handleSubmit()
                    }
                    .onKeyPress(.downArrow) {
                        guard isCommandPopupVisible, !slashSuggestions.isEmpty else { return .ignored }
                        selectedSuggestionIndex = (activeSuggestionIndex + 1) % slashSuggestions.count
                        return .handled
                    }
                    .onKeyPress(.upArrow) {
                        if text.isEmpty, !isGenerating, !isEditing {
                            onEditPrevious()
                            return .handled
                        }
                        guard isCommandPopupVisible, !slashSuggestions.isEmpty else { return .ignored }
                        selectedSuggestionIndex = (activeSuggestionIndex - 1 + slashSuggestions.count) % slashSuggestions.count
                        return .handled
                    }
                    .onKeyPress(.tab) {
                        guard isCommandPopupVisible, !slashSuggestions.isEmpty else { return .ignored }
                        let suggestion = slashSuggestions[activeSuggestionIndex]
                        completeSuggestion(suggestion, forceInsertOnly: true)
                        return .handled
                    }
                    .onKeyPress(.escape) {
                        if !isCommandPopupVisible, isGenerating {
                            onStop()
                            return .handled
                        }
                        if !isCommandPopupVisible, isEditing {
                            onCancelEdit()
                            return .handled
                        }
                        guard isCommandPopupVisible else { return .ignored }
                        isCommandPopupDismissed = true
                        return .handled
                    }
                    .onChange(of: text) { _, _ in
                        isCommandPopupDismissed = false
                        selectedSuggestionIndex = 0
                    }
                    .onChange(of: focusTrigger) { _, _ in
                        isMessageFieldFocused = true
                    }
                    .onChange(of: isMessageFieldFocused) { _, isFocused in
                        if isFocused { onActivity() }
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
                    .accessibilityLabel("Message")
                    .accessibilityHint("Enter a message or slash command for the selected local model.")

                HStack(spacing: controlSpacing) {
                    Menu {
                        Button("Choose Files…", systemImage: "doc.badge.plus") {
                            isAttachmentImporterPresented = true
                        }
                        Button("Photo Library…", systemImage: "photo") {
                            isPhotosPickerPresented = true
                        }
                        .disabled(remainingAttachmentSlots == 0)
                        #if os(iOS)
                        if ChatCameraPicker.isCameraAvailable {
                            Button("Take Photo…", systemImage: "camera") {
                                presentCamera()
                            }
                            .disabled(remainingAttachmentSlots == 0)
                        }
                        #endif
                        Button("Paste Image", systemImage: "photo.on.rectangle") {
                            pasteImageFromClipboard()
                        }
                        if onAddTranscript != nil {
                            Button("Transcribe Audio…", systemImage: "waveform.badge.magnifyingglass") {
                                isTranscriptionPresented = true
                            }
                        }
                        if onUseWorkspace != nil {
                            Button("Document Workspaces", systemImage: "folder") {
                                isWorkspacePresented = true
                            }
                        }

                        Divider()

                        Button("Slash Commands", systemImage: "apple.terminal") {
                            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                text = "/"
                            } else if !text.hasPrefix("/") {
                                text = "/\(text)"
                            }
                            isCommandPopupDismissed = false
                            isMessageFieldFocused = true
                        }

                        if let onSavePrompt {
                            Menu("Saved Prompts", systemImage: "bookmark") {
                                ForEach(savedPrompts) { prompt in
                                    Button(prompt.title) {
                                        onChoosePrompt(PromptVariables.draft(
                                            applying: prompt.content,
                                            to: text,
                                            clipboard: LocalMLXClipboard.paste,
                                            locale: locale
                                        ))
                                        isMessageFieldFocused = true
                                    }
                                }
                                Section("Placeholders: {selection} is the message field, {clipboard}, {date}") {
                                    Button("Save Message as Prompt", systemImage: "plus") { onSavePrompt(text) }
                                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                }
                            }
                        }

                        Menu("Prompt Templates", systemImage: "text.quote") {
                            ForEach(ChatPromptCategory.allCases) { category in
                                Menu(category.title) {
                                    ForEach(ChatPromptTemplate.allCases.filter { $0.category == category }) { template in
                                        Button(template.title, systemImage: template.symbol) {
                                            onChoosePrompt(template.prompt)
                                            isMessageFieldFocused = true
                                        }
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.body.weight(.medium))
                            .foregroundStyle(.secondary)
                            .frame(width: iconButtonSize, height: iconButtonSize)
                            .localMLXTouchTarget()
                    }
                    .menuOrder(.fixed)
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .tint(.primary)
                    #if os(macOS)
                    .contentShape(Circle())
                    #endif
                    .disabled(!isEnabled)
                    .help("Add files, photos, commands or prompt templates")
                    .accessibilityLabel("Add to Message")

                    leadingAccessory

                    Spacer(minLength: 4)

                    trailingAccessory

                    if let onVoiceInput {
                        Button { onVoiceInput($text) } label: {
                            Image(systemName: isVoiceInputActive ? "waveform" : "mic")
                                .font(.body.weight(.medium))
                                .frame(width: iconButtonSize, height: iconButtonSize)
                                .background(isVoiceInputActive ? Color.orange.opacity(0.18) : .clear, in: Circle())
                                .foregroundStyle(isVoiceInputActive ? .orange : .secondary)
                                .localMLXTouchTarget()
                        }
                        .buttonStyle(.plain)
                        #if os(macOS)
                        .contentShape(Circle())
                        #endif
                        .disabled(!isEnabled)
                        .accessibilityLabel(isVoiceInputActive ? "Stop Dictation" : "Dictate a message")
                        .accessibilityValue(isVoiceInputActive ? "Listening" : "Not listening")
                        .help(isVoiceInputActive ? "Stop Dictation" : "Dictate a message")
                    }

                    if isGenerating {
                        Button(action: onStop) {
                            Image(systemName: "stop.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(width: iconButtonSize, height: iconButtonSize)
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.circle)
                        .tint(.red)
                        .help("Stop Generation")
                        .accessibilityLabel("Stop Generation")
                    } else if offersVoiceConversation, let onVoiceConversation {
                        Button(action: onVoiceConversation) {
                            Image(systemName: "waveform")
                                .font(.subheadline.weight(.semibold))
                                .frame(width: iconButtonSize, height: iconButtonSize)
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.circle)
                        .tint(LocalMLXTheme.accent)
                        .disabled(isStopJustReplaced)
                        .help("Start a voice conversation")
                        .accessibilityLabel("Start a voice conversation")
                    } else {
                        Button(action: handleSubmit) {
                            Image(systemName: "arrow.up")
                                .font(.subheadline.weight(.semibold))
                                .frame(width: iconButtonSize, height: iconButtonSize)
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.circle)
                        .tint(LocalMLXTheme.accent)
                        .disabled(!canSend)
                        .accessibilityLabel("Send Message")
                        .accessibilityHint("Sends the message to the selected local model.")
                        .keyboardShortcut(.return, modifiers: .command)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            // Not interactive: the card is a container, and interactive glass tracks
            // touches across its whole area, under the menus opened from it.
            .localMLXFloatingGlass()
            .shadow(
                color: isMessageFieldFocused ? LocalMLXTheme.accent.opacity(0.16) : LocalMLXTheme.cardShadow,
                radius: 18,
                y: 6
            )
            .overlay {
                if isDropTargeted {
                    RoundedRectangle(cornerRadius: ChatStyle.composerCornerRadius, style: .continuous)
                        .strokeBorder(LocalMLXTheme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                } else if isMessageFieldFocused {
                    RoundedRectangle(cornerRadius: ChatStyle.composerCornerRadius, style: .continuous)
                        .strokeBorder(LocalMLXTheme.accentOutline, lineWidth: 1.25)
                }
            }
            .onDrop(of: [.fileURL, .image, .pdf, .plainText], isTargeted: $isDropTargeted) { providers in
                handleDrop(providers)
            }
        }
        .frame(maxWidth: .infinity)
        .photosPicker(
            isPresented: $isPhotosPickerPresented,
            selection: $photoSelection,
            maxSelectionCount: max(remainingAttachmentSlots, 1),
            matching: .images
        )
        .onChange(of: isGenerating) { _, generating in
            guard !generating else { return }
            isStopJustReplaced = true
            Task {
                try? await Task.sleep(for: .seconds(1))
                isStopJustReplaced = false
            }
        }
        .onChange(of: photoSelection) { _, items in
            guard !items.isEmpty else { return }
            photoSelection = []
            onPickImages(items.map(ChatImageSource.photo))
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $isCameraPresented) {
            ChatCameraPicker { image in
                onPickImages([.camera(image)])
            }
            .ignoresSafeArea()
        }
        .alert("Camera Access Is Off", isPresented: $isCameraAccessAlertPresented) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow camera access for Local MLX in Settings to take a photo.")
        }
        #endif
        .sheet(isPresented: $isWorkspacePresented) {
            DocumentWorkspaceView(isPresentedAsSheet: true) { attachments, query in
                onUseWorkspace?(attachments, query)
                isWorkspacePresented = false
            }
            #if os(macOS)
            .frame(minWidth: 720, minHeight: 520)
            #endif
        }
        .sheet(isPresented: $isTranscriptionPresented) {
            AudioTranscriptionSheet { onAddTranscript?($0) }
        }
        .fileImporter(
            isPresented: $isAttachmentImporterPresented,
            allowedContentTypes: [.pdf, .image, .plainText, .markdown, .commaSeparatedText],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                if !urls.isEmpty { onPickDocuments(urls) }
            case .failure(let error):
                onImportFailure(error.localizedDescription)
            }
        }
    }

    private func handleSubmit() {
        guard canSend else { return }

        if isCommandPopupVisible, !slashSuggestions.isEmpty {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed == "/" {
                completeSuggestion(slashSuggestions[activeSuggestionIndex], forceInsertOnly: false)
                return
            }
            if case .unknownCommand = SlashCommandParser.parse(trimmed),
               let highlighted = slashSuggestions[safe: activeSuggestionIndex]
            {
                completeSuggestion(highlighted, forceInsertOnly: false)
                return
            }
        }

        onSend()
    }

    private func completeSuggestion(_ suggestion: SlashCommandSuggestion, forceInsertOnly: Bool) {
        text = suggestion.insertionText
        isMessageFieldFocused = true
        if !forceInsertOnly && suggestion.executesImmediately {
            isCommandPopupDismissed = true
            onSend()
        }
    }

    private func attachmentChip(for attachment: DocumentAttachment) -> some View {
        HStack(spacing: 6) {
            attachmentPreview(for: attachment)
            Text(attachment.fileName)
                .lineLimit(1)
                .truncationMode(.middle)
            if attachment.isTruncated {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Text truncated to local limit")
            }
            Button {
                onRemoveAttachment(attachment.id)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
                    .padding(15)
                    .contentShape(Rectangle())
                    .padding(-15)
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .accessibilityLabel("Remove \(attachment.fileName)")
        }
        .font(.caption)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .localMLXGlass(in: Capsule())
    }

    @ViewBuilder
    private func attachmentPreview(for attachment: DocumentAttachment) -> some View {
        if attachment.format == .image, let data = attachment.imageData {
            AttachmentThumbnailView(
                attachmentID: attachment.id,
                imageData: data,
                fallbackSymbol: attachment.format.symbolName
            )
        } else {
            Image(systemName: attachment.format.symbolName)
                .accessibilityHidden(true)
        }
    }

    #if os(iOS)
    private func presentCamera() {
        Task {
            if await ChatCameraPicker.requestAccess() {
                isCameraPresented = true
            } else {
                isCameraAccessAlertPresented = true
            }
        }
    }
    #endif
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

#Preview("Composer") {
    @Previewable @State var text = "Summarize this document"
    ChatComposerCard(text: $text, isEnabled: true, onSend: {})
        .padding()
        .frame(width: 720)
}
