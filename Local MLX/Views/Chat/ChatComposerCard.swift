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
    @FocusState var isMessageFieldFocused: Bool
    @State var isAttachmentImporterPresented = false
    @State private var selectedSuggestionIndex = 0
    @State var isCommandPopupDismissed = false
    @State private var isDropTargeted = false
    /// The voice button takes the place of Stop: a late click on Stop must not start the microphone.
    @State var isStopJustReplaced = false
    @State var isPhotosPickerPresented = false
    @State private var photoSelection: [PhotosPickerItem] = []
    @State var isWorkspacePresented = false
    @State var isTranscriptionPresented = false
    #if os(iOS)
    @State private var isCameraPresented = false
    @State private var isCameraAccessAlertPresented = false
    @State private var isScannerPresented = false
    /// Words the camera access alert for what was asked.
    @State private var isCameraNeededForScan = false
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

    private var isCommandPopupVisible: Bool {
        isEnabled && !isCommandPopupDismissed && !slashSuggestions.isEmpty
    }

    private var activeSuggestionIndex: Int {
        guard !slashSuggestions.isEmpty else { return 0 }
        return min(max(selectedSuggestionIndex, 0), slashSuggestions.count - 1)
    }

    @ScaledMetric(relativeTo: .body) private var typeScale: CGFloat = 1

    var iconButtonSize: CGFloat {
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
                    addMenu

                    leadingAccessory

                    Spacer(minLength: 4)

                    // The model name takes the free room before the space beside it does.
                    trailingAccessory
                        .layoutPriority(1)

                    actionButtons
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
        .fullScreenCover(isPresented: $isScannerPresented) {
            DocumentScanView(
                onAttach: { attachment in
                    onActivity()
                    onAddTranscript?(attachment)
                },
                onFailure: onImportFailure
            )
        }
        .alert("Camera Access Is Off", isPresented: $isCameraAccessAlertPresented) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if isCameraNeededForScan {
                Text("Allow camera access for Local MLX in Settings to scan a document.")
            } else {
                Text("Allow camera access for Local MLX in Settings to take a photo.")
            }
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

    func handleSubmit() {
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
    func presentCamera() {
        Task {
            if await ChatCameraPicker.requestAccess() {
                isCameraPresented = true
            } else {
                isCameraNeededForScan = false
                isCameraAccessAlertPresented = true
            }
        }
    }

    func presentScanner() {
        Task {
            if await ChatCameraPicker.requestAccess() {
                isScannerPresented = true
            } else {
                isCameraNeededForScan = true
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
