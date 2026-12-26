import SwiftUI

/// Skills, context usage, instructions, workspace and attachment hints above the composer.
struct ChatComposerContextBar: View {
    let viewModel: LocalChatViewModel
    let modelKind: LocalModelKind
    let selectedAttachments: [DocumentAttachment]
    let isExtracting: Bool
    let onShowInstructions: () -> Void
    let onShowInspector: () -> Void
    let onOpenSkills: (() -> Void)?

    @AppStorage(WebSearchConfiguration.providerKey) private var webSearchProvider = WebSearchProvider.duckDuckGo
    @AppStorage(WebSearchConfiguration.automaticKey) private var automaticWebSearch = false

    var body: some View {
        let activeSkills = viewModel.activeSkillsForCurrentConversation()
        let enabledSkills = viewModel.installedSkills.filter(\.isEnabled)
        let skillBudget = viewModel.skillContextBudget()
        if viewModel.isPrivateChat || viewModel.isWebSearchEnabled || automaticWebSearch && viewModel.offersWebSearchTool || !viewModel.memoriesUsed.isEmpty || viewModel.contextTokenCount != nil || !viewModel.currentSystemInstruction.isEmpty || !activeSkills.isEmpty || (!viewModel.installedSkills.isEmpty && viewModel.hasMessages) || viewModel.activeToolWorkspaceName != nil || (!selectedAttachments.isEmpty && modelKind == .text) || isExtracting {
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    if viewModel.isPrivateChat {
                        Label("Private Chat", systemImage: "eye.slash")
                            .foregroundStyle(LocalMLXTheme.accent)
                            .help("This chat is not saved, synced or remembered.")
                    }
                    if viewModel.isWebSearchEnabled {
                        Label("Your message is sent to the web", systemImage: "globe")
                            .help("Search the web before answering. Your message is sent to \(webSearchProvider.recipient).")
                    } else if automaticWebSearch, viewModel.offersWebSearchTool {
                        Label("The model may search the web", systemImage: "globe")
                            .help("The model sends search words to \(webSearchProvider.recipient) when it needs to.")
                    }
                    if !viewModel.installedSkills.isEmpty && (viewModel.hasMessages || !activeSkills.isEmpty) {
                        Menu {
                            if enabledSkills.isEmpty {
                                Text("No Enabled Skills")
                            } else {
                                ForEach(enabledSkills) { skill in
                                    let isActive = viewModel.activeSkillIDs.contains(skill.id)
                                    Button {
                                        Task { await viewModel.toggleConversationSkill(skill.id) }
                                    } label: {
                                        if isActive {
                                            Label(skill.name, systemImage: "checkmark")
                                        } else {
                                            Text(skill.name)
                                        }
                                    }
                                }
                            }
                            if !activeSkills.isEmpty {
                                Divider()
                                Button("Clear Active Skills", role: .destructive) {
                                    Task { await viewModel.clearConversationSkills() }
                                }
                            }
                            if let onOpenSkills {
                                Divider()
                                Button("Manage Skills…", action: onOpenSkills)
                            }
                        } label: {
                            Label(
                                activeSkills.isEmpty
                                    ? "Skills"
                                    : "Skills (\(activeSkills.count) · ~\(skillBudget.estimatedTokens) tok)",
                                systemImage: "sparkles.rectangle.stack"
                            )
                            .foregroundStyle(activeSkills.isEmpty ? AnyShapeStyle(.secondary) : AnyShapeStyle(LocalMLXTheme.accent))
                        }
                        .menuStyle(.borderlessButton)
                        .help("Attach reusable skills to this conversation without loading a model.")
                    }
                    if !viewModel.memoriesUsed.isEmpty, viewModel.hasMessages {
                        ChatMemoryUsedButton(entries: viewModel.memoriesUsed)
                    }
                    if let contextTokenCount = viewModel.contextTokenCount {
                        Label(
                            "Last prompt: \(contextTokenCount.formatted()) tokens",
                            systemImage: "text.alignleft"
                        )
                        .help("Prompt tokens reported by the model for the most recent reply. This is not the model's total context limit.")
                    }
                    if !viewModel.currentSystemInstruction.isEmpty {
                        Button(action: onShowInstructions) {
                            Label("Custom Instructions", systemImage: "text.badge.star")
                                .foregroundStyle(LocalMLXTheme.accent)
                        }
                        .buttonStyle(.plain)
                    }
                    if let workspaceName = viewModel.activeToolWorkspaceName {
                        Button(action: onShowInspector) {
                            Label(workspaceName, systemImage: "folder")
                                .foregroundStyle(LocalMLXTheme.accent)
                        }
                        .buttonStyle(.plain)
                    }
                    if let imageAttachment = selectedAttachments.first(where: { $0.format == .image && $0.imageData != nil }),
                       modelKind == .text {
                        Label {
                            Text(
                                imageAttachment.extractedText.isEmpty
                                    ? "No text was found in this image; choose a vision model to ask about it."
                                    : "Text models use extracted text from images."
                            )
                        } icon: {
                            Image(systemName: "text.viewfinder")
                        }
                    }
                    if isExtracting {
                        ProgressView("Reading Local Documents")
                            .controlSize(.small)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .font(.caption)
            .foregroundStyle(.secondary)
            // The transcript scrolls under this line, which would otherwise be read through it.
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.regularMaterial, in: .capsule)
        }
    }
}

/// Says how many remembered facts the latest reply was given, and lists them.
private struct ChatMemoryUsedButton: View {
    let entries: [MemoryEntry]

    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            Label("Memory: \(entries.count)", systemImage: "brain")
        }
        .buttonStyle(.plain)
        .help("Remembered facts given to the model for the latest reply")
        .popover(isPresented: $isPresented) {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Used for the latest reply")
                        .font(.headline)
                    ForEach(entries) { entry in
                        Label(entry.text, systemImage: entry.pinned ? "pin.fill" : entry.category.symbolName)
                            .font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(LocalMLXTheme.Spacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: 300)
            .frame(maxHeight: 320)
            .presentationCompactAdaptation(.popover)
        }
    }
}
