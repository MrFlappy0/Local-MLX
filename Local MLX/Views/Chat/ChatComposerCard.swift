import ImageIO
import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct ChatComposerCard: View {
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

    @Environment(\.locale) private var locale
    @FocusState private var isMessageFieldFocused: Bool
    @State private var isAttachmentImporterPresented = false
    @State private var selectedSuggestionIndex = 0
    @State private var isCommandPopupDismissed = false
    @State private var isDropTargeted = false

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
        onCancelEdit: @escaping () -> Void = {},
        onPickDocuments: @escaping ([URL]) -> Void = { _ in },
        onRemoveAttachment: @escaping (UUID) -> Void = { _ in },
        onImportFailure: @escaping (String) -> Void = { _ in },
        onVoiceInput: ((Binding<String>) -> Void)? = nil,
        isVoiceInputActive: Bool = false,
        onActivity: @escaping () -> Void = {}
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
        self.onCancelEdit = onCancelEdit
        self.onPickDocuments = onPickDocuments
        self.onRemoveAttachment = onRemoveAttachment
        self.onImportFailure = onImportFailure
        self.onVoiceInput = onVoiceInput
        self.isVoiceInputActive = isVoiceInputActive
        self.onActivity = onActivity
    }

    private var canSend: Bool {
        isEnabled && !isGenerating && !isVoiceInputActive && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
        return 40 * typeScale
        #else
        return 34 * typeScale
        #endif
    }

    private var suggestionIconSize: CGFloat { 22 * typeScale }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isCommandPopupVisible {
                slashSuggestionsCard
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
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                        .accessibilityLabel("Cancel Editing Prompt")
                    }
                    .foregroundStyle(.secondary)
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

                TextField("Message", text: $text, axis: .vertical)
                    .lineLimit(1...6)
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

                HStack(spacing: 6) {
                    Menu {
                        Button("Choose Files…", systemImage: "doc.badge.plus") {
                            isAttachmentImporterPresented = true
                        }
                        Button("Paste Image", systemImage: "photo.on.rectangle") {
                            pasteImageFromClipboard()
                        }
                    } label: {
                        Image(systemName: "paperclip")
                            .font(.subheadline.weight(.medium))
                            .frame(width: iconButtonSize, height: iconButtonSize)
                            .background(LocalMLXTheme.subtleFill, in: Circle())
                    }
                    .menuStyle(.borderlessButton)
                    .contentShape(Circle())
                    .disabled(!isEnabled)
                    .help("Attach Documents or Paste Image")
                    .accessibilityLabel("Attach Documents")

                    Button {
                        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            text = "/"
                        } else if !text.hasPrefix("/") {
                            text = "/\(text)"
                        }
                        isCommandPopupDismissed = false
                        isMessageFieldFocused = true
                    } label: {
                        Image(systemName: "apple.terminal")
                            .font(.subheadline.weight(.medium))
                            .frame(width: iconButtonSize, height: iconButtonSize)
                            .background(
                                text.hasPrefix("/") ? LocalMLXTheme.accentWash : LocalMLXTheme.subtleFill,
                                in: Circle()
                            )
                            .foregroundStyle(text.hasPrefix("/") ? LocalMLXTheme.accent : .primary)
                    }
                    .buttonStyle(.plain)
                    .contentShape(Circle())
                    .disabled(!isEnabled)
                    .help("Slash Commands (/offthink, /onthink, /help)")
                    .accessibilityLabel("Slash Commands")

                    Menu {
                        ForEach(ChatPromptCategory.allCases) { category in
                            Section(category.title) {
                                ForEach(ChatPromptTemplate.allCases.filter { $0.category == category }) { template in
                                    Button(template.title, systemImage: template.symbol) {
                                        onChoosePrompt(template.prompt)
                                        isMessageFieldFocused = true
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "text.quote")
                            .font(.subheadline.weight(.medium))
                            .frame(width: iconButtonSize, height: iconButtonSize)
                            .background(LocalMLXTheme.subtleFill, in: Circle())
                    }
                    .menuStyle(.borderlessButton)
                    .contentShape(Circle())
                    .disabled(!isEnabled)
                    .help("Choose a reusable prompt")
                    .accessibilityLabel("Prompt Templates")

                    if let onVoiceInput {
                        Button { onVoiceInput($text) } label: {
                            Image(systemName: isVoiceInputActive ? "waveform" : "mic")
                                .font(.subheadline.weight(.medium))
                                .frame(width: iconButtonSize, height: iconButtonSize)
                                .background(
                                    isVoiceInputActive ? Color.orange.opacity(0.18) : LocalMLXTheme.subtleFill,
                                    in: Circle()
                                )
                                .foregroundStyle(isVoiceInputActive ? .orange : .primary)
                        }
                        .buttonStyle(.plain)
                        .contentShape(Circle())
                        .disabled(!isEnabled)
                        .accessibilityLabel(isVoiceInputActive ? "Stop Dictation" : "Dictate a message")
                        .accessibilityValue(isVoiceInputActive ? "Listening" : "Not listening")
                        .help(isVoiceInputActive ? "Stop Dictation" : "Dictate a message")
                    }

                    #if os(macOS)
                    Text("Return to send · / for commands")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .padding(.leading, 4)
                    #endif

                    Spacer(minLength: 4)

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
            .padding(.vertical, 10)
            .background(LocalMLXTheme.cardBackground, in: RoundedRectangle(cornerRadius: ChatStyle.composerCornerRadius, style: .continuous))
            .shadow(color: ChatStyle.composerShadow, radius: 12, y: 4)
            .overlay {
                if isDropTargeted {
                    RoundedRectangle(cornerRadius: ChatStyle.composerCornerRadius, style: .continuous)
                        .strokeBorder(LocalMLXTheme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                } else {
                    RoundedRectangle(cornerRadius: ChatStyle.composerCornerRadius, style: .continuous)
                        .strokeBorder(
                            isMessageFieldFocused ? LocalMLXTheme.accentOutline : LocalMLXTheme.outline,
                            lineWidth: isMessageFieldFocused ? 1.25 : 1
                        )
                }
            }
            .onDrop(of: [.fileURL, .image, .pdf, .plainText], isTargeted: $isDropTargeted) { providers in
                handleDrop(providers)
            }
        }
        .frame(maxWidth: .infinity)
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

    private var slashSuggestionsCard: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(slashSuggestions.enumerated()), id: \.element.id) { index, suggestion in
                        let isSelected = index == activeSuggestionIndex
                        Button {
                            completeSuggestion(suggestion, forceInsertOnly: false)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: suggestion.iconName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(isSelected ? LocalMLXTheme.accent : .secondary)
                                    .frame(width: suggestionIconSize, height: suggestionIconSize)
                                    .background(
                                        isSelected ? LocalMLXTheme.accentWash : LocalMLXTheme.subtleFill,
                                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    )

                                HStack(spacing: 6) {
                                    Text(suggestion.displayTitle)
                                        .font(.subheadline.weight(.semibold).monospaced())
                                        .foregroundStyle(.primary)
                                    if let hint = suggestion.argumentHint {
                                        Text(hint)
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.tertiary)
                                    }
                                }

                                Spacer(minLength: 8)

                                if let subtitleKey = suggestion.subtitleKey {
                                    Text(localizedString(String.LocalizationValue(subtitleKey), locale: locale))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                } else if let subtitleLiteral = suggestion.subtitleLiteral {
                                    Text(subtitleLiteral)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                isSelected ? LocalMLXTheme.accentWash : .clear,
                                in: RoundedRectangle(cornerRadius: LocalMLXTheme.compactCornerRadius, style: .continuous)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(suggestion.id)
                    }
                }
                .padding(6)
            }
            .frame(maxHeight: 220)
            .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
            .shadow(color: .black.opacity(0.06), radius: 8, y: 2)
            .onChange(of: activeSuggestionIndex) { _, newIndex in
                guard slashSuggestions.indices.contains(newIndex) else { return }
                proxy.scrollTo(slashSuggestions[newIndex].id, anchor: .center)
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
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .accessibilityLabel("Remove \(attachment.fileName)")
        }
        .font(.caption)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(LocalMLXTheme.cardBackground, in: Capsule())
        .overlay {
            Capsule().strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
        }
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

    private func pasteImageFromClipboard() {
        #if os(macOS)
        let imageData: Data? = {
            if let tiff = NSPasteboard.general.data(forType: .tiff),
               let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                return png
            }
            if let png = NSPasteboard.general.data(forType: .png) {
                return png
            }
            return nil
        }()
        #else
        let imageData = UIPasteboard.general.image?.pngData()
        #endif

        guard let imageData, !imageData.isEmpty else {
            onImportFailure(localizedString("No image found in the clipboard.", locale: locale))
            return
        }
        Task.detached(priority: .userInitiated) {
            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("pasted-\(UUID().uuidString).png")
            do {
                try imageData.write(to: tempURL)
                await MainActor.run {
                    onPickDocuments([tempURL])
                }
            } catch {
                let message = error.localizedDescription
                await MainActor.run {
                    onImportFailure(message)
                }
            }
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard isEnabled, !providers.isEmpty else { return false }
        var handledAny = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                handledAny = true
                provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, error in
                    if let error {
                        Task { @MainActor in onImportFailure(error.localizedDescription) }
                        return
                    }
                    guard let resolvedURL = data.flatMap({ URL(dataRepresentation: $0, relativeTo: nil) }) else {
                        Task { @MainActor in
                            onImportFailure(localizedString("The dropped item could not be read.", locale: locale))
                        }
                        return
                    }
                    Task { @MainActor in
                        onPickDocuments([resolvedURL])
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                handledAny = true
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
                    if let error {
                        Task { @MainActor in onImportFailure(error.localizedDescription) }
                        return
                    }
                    guard let data, !data.isEmpty else {
                        Task { @MainActor in
                            onImportFailure(localizedString("The dropped item could not be read.", locale: locale))
                        }
                        return
                    }
                    let destination = FileManager.default.temporaryDirectory
                        .appendingPathComponent("dropped-\(UUID().uuidString).png")
                    do {
                        try data.write(to: destination)
                    } catch {
                        Task { @MainActor in onImportFailure(error.localizedDescription) }
                        return
                    }
                    Task { @MainActor in
                        onPickDocuments([destination])
                    }
                }
            }
        }
        return handledAny
    }
}

private struct AttachmentThumbnailView: View {
    @ScaledMetric(relativeTo: .body) private var thumbnailSize: CGFloat = 22

    let attachmentID: UUID
    let imageData: Data
    let fallbackSymbol: String

    @State private var thumbnailImage: Image?

    var body: some View {
        Group {
            if let thumbnailImage {
                thumbnailImage
                    .resizable()
                    .scaledToFill()
                    .frame(width: thumbnailSize, height: thumbnailSize)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            } else {
                Image(systemName: fallbackSymbol)
                    .frame(width: thumbnailSize, height: thumbnailSize)
            }
        }
        .accessibilityHidden(true)
        .task(id: attachmentID) {
            let data = imageData
            let cgImage = await Task.detached(priority: .userInitiated) {
                Self.makeThumbnailCGImage(from: data)
            }.value
            guard !Task.isCancelled, let cgImage else { return }
            #if os(macOS)
            thumbnailImage = Image(
                nsImage: NSImage(
                    cgImage: cgImage,
                    size: NSSize(width: cgImage.width, height: cgImage.height)
                )
            )
            #else
            thumbnailImage = Image(uiImage: UIImage(cgImage: cgImage))
            #endif
        }
    }

    nonisolated private static func makeThumbnailCGImage(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 88
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
