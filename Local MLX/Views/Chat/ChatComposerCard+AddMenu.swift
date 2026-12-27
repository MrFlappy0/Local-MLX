import SwiftUI

/// The "+" menu: files, photos, commands, saved prompts and templates.
extension ChatComposerCard {
    var addMenu: some View {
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
            if DocumentScanView.isSupported, onAddTranscript != nil {
                Button("Scan Document…", systemImage: "doc.viewfinder") {
                    presentScanner()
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
    }
}
