import SwiftUI

/// The strip under the composer: skills, instructions, workspace, notices and the context meter.
struct ChatComposerContextBar: View {
    let viewModel: LocalChatViewModel
    let settings: GenerationSettings
    let modelKind: LocalModelKind
    let selectedAttachments: [DocumentAttachment]
    let isExtracting: Bool
    let onShowInstructions: () -> Void
    let onShowInspector: () -> Void
    let onOpenSkills: (() -> Void)?
    let onOpenRuntimeSettings: () -> Void

    @AppStorage(WebSearchConfiguration.providerKey) private var webSearchProvider = WebSearchProvider.duckDuckGo
    @AppStorage(WebSearchConfiguration.automaticKey) private var automaticWebSearch = false
    /// Read so the web notice follows a profile changed while the chat is on screen.
    @AppStorage(AgentProfile.storageKey) private var savedProfile: Data?

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.locale) private var locale

    var body: some View {
        let speed = liveSpeed
        if hasItems || speed != nil || ContextMeterButton.isNeeded(viewModel: viewModel) {
            HStack(spacing: LocalMLXTheme.Spacing.xs) {
                ScrollView(.horizontal) {
                    items
                }
                .scrollIndicators(.hidden)
                // A horizontal scroll view would otherwise take all the height it is offered.
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

                if let speed {
                    Text("\(speed.formatted(.number.precision(.fractionLength(1)).locale(locale))) tok/s")
                        .font(LocalMLXTheme.Typography.readout)
                        .foregroundStyle(LocalMLXTheme.Ink.secondary)
                        .lineLimit(1)
                        .fixedSize()
                }
                ContextMeterButton(
                    viewModel: viewModel,
                    settings: settings,
                    onOpenRuntimeSettings: onOpenRuntimeSettings
                )
            }
            .padding(.horizontal, LocalMLXTheme.Spacing.sm)
            .frame(minHeight: LocalMLXTheme.Metrics.readoutHeight)
        }
    }

    /// Shown in regular width only; the speed is also under each finished reply.
    private var liveSpeed: Double? {
        guard viewModel.isGenerating, horizontalSizeClass != .compact,
              let speed = viewModel.liveTokensPerSecond, speed > 0 else { return nil }
        return speed
    }

    private var hasItems: Bool {
        viewModel.isPrivateChat
            || viewModel.isWebSearchEnabled
            || automaticWebSearch && viewModel.offersWebSearchTool
            || !viewModel.memoriesUsed.isEmpty && viewModel.hasMessages
            || !viewModel.currentSystemInstruction.isEmpty
            || !viewModel.installedSkills.isEmpty
                && (viewModel.hasMessages || !viewModel.activeSkillsForCurrentConversation().isEmpty)
            || viewModel.activeToolWorkspaceName != nil
            || !selectedAttachments.isEmpty && modelKind == .text
            || isExtracting
    }

    private var items: some View {
        let activeSkills = viewModel.activeSkillsForCurrentConversation()
        let enabledSkills = viewModel.installedSkills.filter(\.isEnabled)
        let skillBudget = viewModel.skillContextBudget()
        return HStack(spacing: LocalMLXTheme.Spacing.xs) {
                if viewModel.isPrivateChat {
                    Label("Private Chat", systemImage: "eye.slash")
                        .modifier(ReadoutNotice(tint: LocalMLXTheme.accent))
                        .help("This chat is not saved, synced or remembered.")
                }
                if viewModel.isWebSearchEnabled {
                    Label("Your message is sent to the web", systemImage: "globe")
                        .modifier(ReadoutNotice())
                        .help("Search the web before answering. Your message is sent to \(webSearchProvider.recipient).")
                } else if automaticWebSearch, AgentProfile(data: savedProfile).allows(.webSearch),
                          viewModel.offersWebSearchTool {
                    Label("The model may search the web", systemImage: "globe")
                        .modifier(ReadoutNotice())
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
                    }
                    .menuStyle(.button)
                    .buttonStyle(.gaugeChip(isActive: !activeSkills.isEmpty))
                    .fixedSize()
                    .help("Attach reusable skills to this conversation without loading a model.")
                }
                if !viewModel.memoriesUsed.isEmpty, viewModel.hasMessages {
                    ChatMemoryUsedButton(entries: viewModel.memoriesUsed)
                }
                if !viewModel.currentSystemInstruction.isEmpty {
                    Button(action: onShowInstructions) {
                        Label("Custom Instructions", systemImage: "text.badge.star")
                    }
                    .buttonStyle(.gaugeChip(isActive: true))
                }
                if let workspaceName = viewModel.activeToolWorkspaceName {
                    Button(action: onShowInspector) {
                        Label(workspaceName, systemImage: "folder")
                    }
                    .buttonStyle(.gaugeChip(isActive: true))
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
                    .modifier(ReadoutNotice())
                }
                if isExtracting {
                    ProgressView("Reading Local Documents")
                        .controlSize(.small)
                        .modifier(ReadoutNotice())
                }
            }
    }
}

/// A line of the strip that informs and does nothing.
private struct ReadoutNotice: ViewModifier {
    var tint = LocalMLXTheme.Ink.secondary

    func body(content: Content) -> some View {
        content
            .font(LocalMLXTheme.Typography.metadata)
            .foregroundStyle(tint)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, LocalMLXTheme.Spacing.sm)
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
        .buttonStyle(.gaugeChip)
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
