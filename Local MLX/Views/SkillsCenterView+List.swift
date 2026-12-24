import Observation
import SwiftUI
import UniformTypeIdentifiers

extension SkillsCenterView {
    private var permissionsSafetyMessage: String {
        localizedString(
            "Skills inject Markdown instructions into prompts within your context budget. They cannot run scripts, touch files, or access the network. Any executable script detected in an imported folder or ZIP archive is skipped and never executed.",
            locale: locale
        )
    }

    var permissionsSafetyNotice: some View {
        LocalMLXInlineNotice(
            tone: .info,
            title: "Permissions & Execution Limits",
            message: permissionsSafetyMessage
        )
    }

    /// The same limits without a tinted box, for rows that already sit in a grouped form.
    var permissionsSafetyText: some View {
        Label {
            Text(permissionsSafetyMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "lock.shield")
                .foregroundStyle(LocalMLXTheme.accent)
        }
    }

    var skillsListColumn: some View {
        VStack(spacing: 0) {
            skillsFilterBar
                .padding(.horizontal, 12)
                .padding(.vertical, 10)

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if !customSkills.isEmpty {
                        Text("Installed & Custom")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.top, 8)
                        ForEach(customSkills) { skill in
                            selectableSkillRow(skill)
                        }
                    }

                    if !builtInSkills.isEmpty {
                        Text("Built-In")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.top, 8)
                        ForEach(builtInSkills) { skill in
                            selectableSkillRow(skill)
                        }
                    }
                }
                .padding(8)
            }
            .overlay {
                if !isLoading && filteredSkills.isEmpty {
                    emptySkillsState
                }
            }
        }
    }

    var emptySkillsState: some View {
        LocalMLXEmptyState(
            title: "No Matching Skills",
            message: "Try another search or filter."
        ) {
            Button("Reset Filters") {
                searchText = ""
                selectedFilter = .all
            }
            .buttonStyle(.bordered)
        }
    }

    var skillsFilterBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                filterChips
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private var filterChips: some View {
            LocalMLXFilterChip(title: "All", isSelected: selectedFilter == .all) {
                selectedFilter = .all
            }
            LocalMLXFilterChip(title: "Favorites", isSelected: selectedFilter == .favorites) {
                selectedFilter = .favorites
            }
            LocalMLXFilterChip(title: "Enabled", isSelected: selectedFilter == .enabled) {
                selectedFilter = .enabled
            }
            ForEach(LocalSkillCategory.allCases) { category in
                LocalMLXFilterChip(
                    verbatim: category.displayTitle,
                    isSelected: selectedFilter == .category(category)
                ) {
                    selectedFilter = .category(category)
                }
            }
    }

    func selectableSkillRow(_ skill: LocalSkill) -> some View {
        let isSelected = selectedSkill?.id == skill.id
        return Button {
            selectedSkillID = skill.id
            showingCompactDetail = true
        } label: {
            skillListRow(skill)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                #if os(iOS)
                .frame(minHeight: 44)
                #endif
                .background(
                    isSelected ? LocalMLXTheme.accentWash : Color.clear,
                    in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.small, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    func skillListRow(_ skill: LocalSkill) -> some View {
        let isAttached = chatViewModel?.activeSkillIDs.contains(skill.id) == true
        return HStack(spacing: 12) {
            SkillIcon(category: skill.category)
                .saturation(skill.isEnabled ? 1 : 0)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(skill.name)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    if skill.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                    if isAttached {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption2)
                            .foregroundStyle(LocalMLXTheme.accent)
                    }
                    if !skill.unsupportedScripts.isEmpty {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .help("Contains unsupported scripts that are never executed.")
                    }
                }
                Text(skill.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }

            Spacer(minLength: 4)

            if isEmbeddedInSettings {
                Toggle("", isOn: Binding(
                    get: { skill.isEnabled },
                    set: { _ in Task { await toggleEnabled(skill.id) } }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .accessibilityLabel(localizedString("Enable \(skill.name)", locale: locale))
            } else {
                Text("~\(skill.estimatedTokenCount) tok")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .opacity(skill.isEnabled ? 1 : 0.6)
        .contextMenu {
            if let chatViewModel, skill.isEnabled {
                Button(isAttached ? "Remove from Active Chat" : "Use in Active Chat") {
                    Task { await chatViewModel.toggleConversationSkill(skill.id) }
                }
            }
            Button(skill.isEnabled ? "Disable" : "Enable") {
                Task { await toggleEnabled(skill.id) }
            }
            Button(skill.isFavorite ? "Unfavorite" : "Favorite") {
                Task { await toggleFavorite(skill.id) }
            }
            Divider()
            Button("Duplicate") {
                Task { await duplicateSkill(skill.id) }
            }
            Button("Export SKILL.md…") {
                exportSkill(skill)
            }
            if !skill.isBuiltIn {
                Button("Edit…") {
                    editingSkill = skill
                }
                Button("Delete", role: .destructive) {
                    skillPendingDeletion = skill
                    isDeleteConfirmationPresented = true
                }
            }
        }
    }

}

/// A tinted tile that makes skill categories recognizable at a glance.
struct SkillIcon: View {
    let category: LocalSkillCategory
    var size: CGFloat = 34

    private var tint: Color {
        switch category {
        case .development: .indigo
        case .writing: .orange
        case .research: .teal
        case .analysis: .blue
        case .planning: .pink
        case .productivity: .purple
        case .custom: .gray
        }
    }

    var body: some View {
        Image(systemName: category.symbolName)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(tint.gradient, in: RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
            .accessibilityHidden(true)
    }
}
