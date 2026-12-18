import Foundation
import SwiftUI

struct ChatFeedbackBannerState: Equatable {
    let id: UUID
    let icon: String
    let message: String
    let isWarning: Bool
}

struct ChatFeedbackBannerView: View {
    let state: ChatFeedbackBannerState
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: state.icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(state.isWarning ? .orange : LocalMLXTheme.accent)
            Text(state.message)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(2)
            Spacer(minLength: 4)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(LocalMLXTheme.cardBackground, in: Capsule())
        .overlay {
            Capsule().strokeBorder(
                state.isWarning ? Color.orange.opacity(0.35) : LocalMLXTheme.outline,
                lineWidth: 1
            )
        }
        .shadow(color: .black.opacity(0.05), radius: 5, y: 2)
    }
}

struct SlashCommandHelpSheet: View {
    let onSelectCommand: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Prefix any message with / to control thinking, models, sampling, or export. Start with // to send a literal slash.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Section("Slash Commands") {
                    ForEach(SlashCommandKind.allCases) { command in
                        Button {
                            onSelectCommand(command.defaultInsertionText)
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: command.iconName)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(LocalMLXTheme.accent)
                                    .frame(width: 24)
                                    .padding(.top, 2)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(command.trigger)
                                            .font(.subheadline.weight(.semibold).monospaced())
                                            .foregroundStyle(.primary)
                                        if let hint = command.argumentHint {
                                            Text(hint)
                                                .font(.caption.monospaced())
                                                .foregroundStyle(.secondary)
                                        }
                                    }

                                    Text(localizedString(String.LocalizationValue(command.summaryLocalizationKey), locale: locale))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 3)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("Slash Commands")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 480)
        #endif
    }
}

struct ConversationInstructionsSheet: View {
    @Binding var instruction: String
    let onSave: () -> Void
    let onCancel: () -> Void

    var body: some View {
        Form {
            Section {
                TextEditor(text: $instruction)
                    .frame(minHeight: 180)
                    .accessibilityLabel("Conversation Instructions")
                HStack(spacing: 6) {
                    Text("These instructions apply to this conversation and stay on this device.")
                        .foregroundStyle(.secondary)
                    Spacer()
                    if instruction.count > 8_000 {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                            .accessibilityHidden(true)
                    }
                    Text("\(instruction.count)/8,000")
                        .monospacedDigit()
                        .foregroundStyle(instruction.count > 8_000 ? Color.red : Color.secondary)
                }
                .font(.caption)
            } header: {
                Text("Conversation Instructions")
            }

            Section("Start from a preset") {
                Menu("Choose a preset") {
                    ForEach(ConversationInstructionPreset.allCases) { preset in
                        Button(preset.title) { instruction = preset.instructions }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Conversation Instructions")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", action: onCancel)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: onSave)
                    .disabled(instruction.count > 8_000)
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 380)
        #endif
    }
}

struct ChatEmptyState: View {
    @ScaledMetric(relativeTo: .title2) private var iconSize: CGFloat = 22
    let onOpenDiscover: () -> Void
    let onOpenModels: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 14) {
                    Image(systemName: "cpu.fill")
                        .font(.system(size: iconSize, weight: .semibold))
                        .foregroundStyle(LocalMLXTheme.accent)
                        .frame(width: 52, height: 52)
                        .background(
                            LocalMLXTheme.accentWash,
                            in: RoundedRectangle(cornerRadius: LocalMLXTheme.mediumCornerRadius, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: LocalMLXTheme.mediumCornerRadius, style: .continuous)
                                .strokeBorder(LocalMLXTheme.accentOutline, lineWidth: 1)
                        }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Start with a local model")
                            .font(.title2.weight(.bold))
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Choose or import a model to start chatting privately on this device.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: 12) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Your conversations stay on this device")
                                .font(.subheadline.weight(.semibold))
                            Text("Model discovery and downloads use the network. Once available, models run locally.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } icon: {
                        Image(systemName: "lock.shield")
                            .foregroundStyle(LocalMLXTheme.accent)
                    }

                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Models can support text or vision")
                                .font(.subheadline.weight(.semibold))
                            Text("Choose a model marked Vision to discuss image content. MLX checks its architecture, tokenizer, tensors, and memory when it loads.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } icon: {
                        Image(systemName: "eye")
                            .foregroundStyle(LocalMLXTheme.accent)
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        Button(action: onOpenDiscover) {
                            Label("Browse Hugging Face", systemImage: "globe")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LocalMLXTheme.accent)
                        .controlSize(.large)

                        Button(action: onOpenModels) {
                            Label("Manage Models", systemImage: "square.stack.3d.up")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Button(action: onOpenDiscover) {
                            Label("Browse Hugging Face", systemImage: "globe")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LocalMLXTheme.accent)
                        .controlSize(.large)

                        Button(action: onOpenModels) {
                            Label("Manage Models", systemImage: "square.stack.3d.up")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity, minHeight: 420, alignment: .center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ChatReadyState: View {
    let modelName: String
    let isModelLoaded: Bool
    let onChoosePrompt: (String) -> Void
    let onShowSlashHelp: () -> Void

    private let starterTemplates: [ChatPromptTemplate] = [
        .summarize,
        .explainCode,
        .improveWriting,
        .makePlan
    ]

    private let gridColumns: [GridItem] = [
        GridItem(.adaptive(minimum: 240), spacing: 12, alignment: .leading)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            readyStatusLabel
                            Text("·")
                                .foregroundStyle(.tertiary)
                            Text(modelName)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            readyStatusLabel
                            Text(modelName)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }

                    Text("What would you like to work on?")
                        .font(.title.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Start with a shortcut or write your own request.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                LazyVGrid(
                    columns: gridColumns,
                    alignment: .leading,
                    spacing: 10
                ) {
                    ForEach(starterTemplates) { template in
                        Button {
                            onChoosePrompt(template.prompt)
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: template.symbol)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(LocalMLXTheme.accent)
                                    .frame(width: 24, height: 24)
                                    .background(LocalMLXTheme.subtleFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(template.title)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text(template.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
                            .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
                            .contentShape(RoundedRectangle(cornerRadius: LocalMLXTheme.mediumCornerRadius, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .help("Insert this prompt in the message field")
                    }
                }

                HStack(spacing: 12) {
                    Button(action: onShowSlashHelp) {
                        Label("Type /skill, /offthink, /temp, or /help in the composer", systemImage: "apple.terminal")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: 740, alignment: .leading)
            .frame(maxWidth: .infinity, minHeight: 420, alignment: .center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var readyStatusLabel: some View {
        Label(
            isModelLoaded ? "Ready on this device" : "Model will load when you send",
            systemImage: isModelLoaded ? "checkmark.circle.fill" : "memorychip"
        )
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
    }
}
