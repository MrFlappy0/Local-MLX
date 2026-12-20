import Observation
import SwiftUI
import UniformTypeIdentifiers

extension SkillsCenterView {
    @ViewBuilder
    var skillDetailColumn: some View {
        if let skill = selectedSkill {
            skillDetailContent(skill)
        } else {
            VStack(spacing: LocalMLXTheme.Spacing.lg) {
                permissionsSafetyNotice
                    .frame(maxWidth: 580)
                ContentUnavailableView(
                    "Select a Skill",
                    systemImage: "sparkles.rectangle.stack",
                    description: Text("Choose a built-in or imported skill to inspect its instructions, context budget, and security status.")
                )
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    func skillDetailContent(_ skill: LocalSkill) -> some View {
        let isAttached = chatViewModel?.activeSkillIDs.contains(skill.id) == true
        return Form {
            if let errorMessage {
                Section {
                    LocalMLXInlineNotice(
                        tone: .warning,
                        message: errorMessage,
                        onDismiss: { self.errorMessage = nil }
                    )
                }
            }
            if let statusBanner {
                Section {
                    LocalMLXInlineNotice(
                        tone: .success,
                        message: statusBanner,
                        onDismiss: { self.statusBanner = nil }
                    )
                }
            }

            Section {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        skillIdentity(skill)
                        Spacer(minLength: 8)
                        skillEnabledToggle(skill)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        skillIdentity(skill)
                        skillEnabledToggle(skill)
                    }
                }

                LocalMLXFlowLayout(spacing: 8, lineSpacing: 8) {
                    skillActionButtons(for: skill, isAttached: isAttached)
                }
            }

            Section("Permissions & Safety") {
                permissionsSafetyNotice
                if !skill.unsupportedScripts.isEmpty {
                    LocalMLXInlineNotice(
                        tone: .warning,
                        title: "Scripts Ignored",
                        message: localizedString(
                            "Unsupported scripts ignored (never executed): \(skill.unsupportedScripts.joined(separator: ", "))",
                            locale: locale
                        )
                    )
                }
            }

            Section("Metadata & Context Budget") {
                LabeledContent("Category", value: skill.category.displayTitle)
                LabeledContent("Estimated Context", value: "~\(skill.estimatedTokenCount) tokens (\(skill.totalCharacterCount) chars)")
                if let version = skill.version {
                    LabeledContent("Version", value: version)
                }
                if let author = skill.author {
                    LabeledContent("Author", value: author)
                }
                if let source = skill.sourceDescription {
                    LabeledContent("Source", value: source)
                }
                if !skill.tags.isEmpty {
                    LabeledContent("Tags", value: skill.tags.joined(separator: ", "))
                }
                if !skill.requiredCapabilities.isEmpty {
                    LabeledContent("Declared Capabilities", value: skill.requiredCapabilities.joined(separator: ", "))
                }
            }

            Section("Instructions") {
                Text(skill.instructions)
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !skill.references.isEmpty {
                Section("Supporting References (\(skill.references.count))") {
                    ForEach(skill.references) { reference in
                        DisclosureGroup("\(reference.fileName) (\(reference.characterCount) chars)") {
                            Text(reference.content)
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    func skillIdentity(_ skill: LocalSkill) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: skill.category.symbolName)
                .font(.title2)
                .foregroundStyle(LocalMLXTheme.accent)
                .frame(width: 44, height: 44)
                .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                LocalMLXFlowLayout(spacing: 8, lineSpacing: 4) {
                    Text(skill.name)
                        .font(.title3.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    if skill.isBuiltIn {
                        LocalMLXStatusPill(title: "Built-In", symbol: "checkmark.seal", tint: .secondary)
                    }
                }
                Text(skill.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    func skillEnabledToggle(_ skill: LocalSkill) -> some View {
        Toggle("Enabled", isOn: Binding(
            get: { skill.isEnabled },
            set: { _ in Task { await toggleEnabled(skill.id) } }
        ))
        .toggleStyle(.switch)
    }

    @ViewBuilder
    func skillActionButtons(for skill: LocalSkill, isAttached: Bool) -> some View {
        if let chatViewModel {
            Button {
                Task { await chatViewModel.toggleConversationSkill(skill.id) }
            } label: {
                Label(
                    isAttached ? "Active in Current Chat" : "Attach to Current Chat",
                    systemImage: isAttached ? "checkmark.circle.fill" : "plus.bubble"
                )
            }
            .buttonStyle(.borderedProminent)
            .tint(isAttached ? .green : LocalMLXTheme.accent)
            .disabled(!skill.isEnabled)
        }

        Button {
            Task { await toggleFavorite(skill.id) }
        } label: {
            Label(
                skill.isFavorite ? "Favorited" : "Favorite",
                systemImage: skill.isFavorite ? "star.fill" : "star"
            )
        }
        .buttonStyle(.bordered)

        Button("Duplicate") {
            Task { await duplicateSkill(skill.id) }
        }
        .buttonStyle(.bordered)

        Button("Export…") {
            exportSkill(skill)
        }
        .buttonStyle(.bordered)

        if !skill.isBuiltIn {
            Button("Edit") {
                editingSkill = skill
            }
            .buttonStyle(.bordered)

            Button("Remove", role: .destructive) {
                skillPendingDeletion = skill
                isDeleteConfirmationPresented = true
            }
            .buttonStyle(.bordered)
        }
    }

}
