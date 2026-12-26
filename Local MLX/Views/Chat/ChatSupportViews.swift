import Foundation
import SwiftUI

struct ChatFeedbackBannerState: Equatable {
    let id: UUID
    let icon: String
    let message: String
    let isWarning: Bool
    /// Set when the banner offers to undo a saved memory.
    var undoMemoryID: UUID?
}

struct ChatFeedbackBannerView: View {
    let state: ChatFeedbackBannerState
    let onDismiss: () -> Void
    var onUndo: (() -> Void)?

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
            if state.undoMemoryID != nil, let onUndo {
                Button("Undo", action: onUndo)
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderless)
                    .localMLXTouchTarget()
            }
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(14)
                    .contentShape(Rectangle())
                    .padding(-14)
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
            .localizedNavigationTitle("Slash Commands")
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
        .localizedNavigationTitle("Conversation Instructions")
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

/// Home of an empty conversation: the mascot and a greeting sit just above the composer.
struct ChatHomeHero: View {
    var isPrivate = false

    var body: some View {
        VStack(spacing: LocalMLXTheme.Spacing.md) {
            Spacer(minLength: 0)
            PointerFollowingAvatar(size: 104)
                .background {
                    Circle()
                        .fill(LocalMLXTheme.accent.opacity(0.18))
                        .blur(radius: 48)
                        .scaleEffect(1.5)
                        .accessibilityHidden(true)
                }
            VStack(spacing: LocalMLXTheme.Spacing.xs) {
                (isPrivate ? Text("Private Chat") : greeting)
                    .font(.title.weight(.semibold))
                Text(isPrivate
                    ? "This chat is not saved, synced or remembered. It disappears when you leave it."
                    : "Private and on your device.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(.bottom, LocalMLXTheme.Spacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var greeting: Text {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: Text("Good morning")
        case 12..<18: Text("Good afternoon")
        default: Text("Good evening")
        }
    }
}

/// Shortcuts shown next to the composer of an empty conversation: one row, wrapped onto more when
/// the screen is wide enough to show them all, scrolling on iPhone.
struct ChatSuggestionChips: View {
    let onChoosePrompt: (String) -> Void
    let onShowSlashHelp: () -> Void

    private let templates: [ChatPromptTemplate] = [.summarize, .explainCode, .improveWriting, .makePlan]

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        Group {
            if horizontalSizeClass == .compact {
                ScrollView(.horizontal) {
                    HStack(spacing: LocalMLXTheme.Spacing.sm) { chips }
                        .padding(.horizontal, LocalMLXTheme.Spacing.lg)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            } else {
                LocalMLXFlowLayout(spacing: LocalMLXTheme.Spacing.sm, lineSpacing: LocalMLXTheme.Spacing.sm) { chips }
                    .padding(.horizontal, LocalMLXTheme.Spacing.xl)
            }
        }
        .frame(maxWidth: ChatStyle.columnWidth)
    }

    @ViewBuilder
    private var chips: some View {
        ForEach(templates) { template in
            chip(Text(template.title), symbol: template.symbol) {
                onChoosePrompt(template.prompt)
            }
        }
        chip(Text("Slash Commands"), symbol: "apple.terminal", action: onShowSlashHelp)
    }

    private func chip(_ title: Text, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label { title } icon: { Image(systemName: symbol).foregroundStyle(LocalMLXTheme.accent) }
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(LocalMLXTheme.cardBackground, in: Capsule())
                .overlay { Capsule().strokeBorder(LocalMLXTheme.outline) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

#Preview("Home") {
    VStack {
        ChatHomeHero()
        ChatSuggestionChips(onChoosePrompt: { _ in }, onShowSlashHelp: {})
    }
    .frame(width: 720, height: 420)
}
