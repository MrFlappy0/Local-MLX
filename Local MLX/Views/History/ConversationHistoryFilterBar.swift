import SwiftUI

enum HistoryFilter: Hashable {
    case all
    case pinned
    case conflicts
    case archived
    case project(String)
}

/// Chips that narrow the history to pinned chats, sync conflicts or one project.
struct ConversationHistoryFilterBar: View {
    @Binding var selectedFilter: HistoryFilter
    let conflictCount: Int
    let archivedCount: Int
    let availableProjects: [String]

    @Environment(\.locale) private var locale

    var body: some View {
        LocalMLXFlowLayout(spacing: 8, lineSpacing: 6) {
            LocalMLXFilterChip(title: "All", isSelected: selectedFilter == .all) {
                selectedFilter = .all
            }
            LocalMLXFilterChip(title: "Pinned", symbol: "pin", isSelected: selectedFilter == .pinned) {
                selectedFilter = .pinned
            }
            if archivedCount > 0 || selectedFilter == .archived {
                LocalMLXFilterChip(
                    title: "Archived",
                    symbol: "archivebox",
                    isSelected: selectedFilter == .archived
                ) {
                    selectedFilter = .archived
                }
            }
            if conflictCount > 0 || selectedFilter == .conflicts {
                LocalMLXFilterChip(
                    title: "Conflict Copies",
                    symbol: "exclamationmark.triangle",
                    isSelected: selectedFilter == .conflicts
                ) {
                    selectedFilter = .conflicts
                }
            }
            if !availableProjects.isEmpty {
                Menu {
                    Button("All Projects") {
                        selectedFilter = .all
                    }
                    Divider()
                    ForEach(availableProjects, id: \.self) { project in
                        Button(project) {
                            selectedFilter = .project(project)
                        }
                    }
                } label: {
                    let activeProject: String? = {
                        if case .project(let name) = selectedFilter { return name }
                        return nil
                    }()
                    Label(
                        activeProject ?? localizedString("Project", locale: locale),
                        systemImage: "folder"
                    )
                    .font(.caption.weight(activeProject != nil ? .semibold : .medium))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .localMLXGlass(
                        in: Capsule(),
                        tint: activeProject != nil ? LocalMLXTheme.accent : nil,
                        interactive: true
                    )
                }
                .menuStyle(.borderlessButton)
                .foregroundStyle({
                    if case .project = selectedFilter { return LocalMLXTheme.accent }
                    return Color.secondary
                }())
            }
        }
    }
}
