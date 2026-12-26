import SwiftUI

extension ChatInspectorView {
    var toolSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Document Tool Calling", systemImage: "wrench.and.screwdriver")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            LabeledContent("Workspace Tool") {
                Picker("Workspace Tool", selection: Binding<UUID?>(
                    get: { viewModel.activeToolWorkspaceID },
                    set: { newID in
                        let match = availableWorkspaces.first(where: { $0.id == newID })
                        viewModel.setActiveToolWorkspace(id: match?.id, name: match?.name)
                    }
                )) {
                    Text("Off").tag(Optional<UUID>.none)
                    ForEach(availableWorkspaces) { workspace in
                        Text(workspace.name).tag(Optional(workspace.id))
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .disabled(isModelBusy)
            }
            .font(.caption)

            Text("Allows the model to search local documents automatically via <tool_call> before replying.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            Toggle(isOn: Binding(
                get: { viewModel.isMCPToolsEnabled },
                set: { enabled in
                    viewModel.isMCPToolsEnabled = enabled
                    if enabled {
                        Task { await viewModel.refreshMCPTools() }
                    }
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Enable Local MCP Tools")
                        .font(.subheadline.weight(.medium))
                    Text(
                        viewModel.availableMCPTools.isEmpty
                            ? "Requires confirmation before running any MCP tool."
                            : "\(viewModel.availableMCPTools.count) local MCP tools ready."
                    )
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    if viewModel.isMCPToolsEnabled, !viewModel.unansweredMCPServers.isEmpty {
                        Text("Not answering: \(viewModel.unansweredMCPServers.joined(separator: "\n"))")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .lineLimit(8)
                            .textSelection(.enabled)
                    }
                }
            }
            .disabled(isModelBusy)
        }
        .inspectorSection()
    }

    var instructionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("System Prompt", systemImage: "text.badge.star")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Menu {
                    Section("Built-in Presets") {
                        ForEach(ConversationInstructionPreset.allCases) { preset in
                            Button(preset.title) {
                                draftInstructions = preset.instructions
                                Task { await viewModel.updateSystemInstruction(preset.instructions) }
                            }
                        }
                    }
                    if !customPrompts.isEmpty {
                        Section("Custom Library") {
                            ForEach(customPrompts) { item in
                                Button(item.title) {
                                    let content = PromptVariables.expand(
                                        item.content,
                                        selection: "",
                                        clipboard: LocalMLXClipboard.paste
                                    )
                                    draftInstructions = content
                                    Task { await viewModel.updateSystemInstruction(content) }
                                }
                            }
                        }
                        Menu("Delete Custom Prompt") {
                            ForEach(customPrompts) { item in
                                Button(item.title, role: .destructive) {
                                    Task { await deleteCustomPrompt(item) }
                                }
                            }
                        }
                    }
                } label: {
                    Text("Presets")
                        .font(.caption2)
                }
                .menuStyle(.borderlessButton)
                .disabled(isModelBusy)
            }

            TextEditor(text: $draftInstructions)
                .font(.caption)
                .frame(minHeight: 88, maxHeight: 160)
                .padding(6)
                .background(LocalMLXTheme.Surface.subtle, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous)
                        .strokeBorder(LocalMLXTheme.outline, lineWidth: 1)
                }
                .accessibilityLabel("System Prompt")

            HStack {
                Text("\(draftInstructions.count)/8,000")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Save Prompt") {
                    newPromptTitle = ""
                    isSavePromptSheetPresented = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(draftInstructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button("Apply") {
                    Task { await viewModel.updateSystemInstruction(draftInstructions) }
                }
                .buttonStyle(.borderedProminent)
                .tint(LocalMLXTheme.accent)
                .controlSize(.small)
                .disabled(
                    isModelBusy
                        || draftInstructions.trimmingCharacters(in: .whitespacesAndNewlines) == viewModel.currentSystemInstruction
                        || draftInstructions.count > 8_000
                )
            }
        }
        .inspectorSection()
    }
}
