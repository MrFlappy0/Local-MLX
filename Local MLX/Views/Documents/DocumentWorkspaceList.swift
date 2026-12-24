import SwiftUI

/// The workspace sidebar: one row per local collection.
struct DocumentWorkspaceList: View {
    let workspaces: [DocumentWorkspace]
    @Binding var selectedWorkspaceID: UUID?
    let onRename: (DocumentWorkspace) -> Void
    let onRemove: (DocumentWorkspace) -> Void

    var body: some View {
        List {
            ForEach(workspaces) { workspace in
                let isSelected = selectedWorkspaceID == workspace.id
                Button {
                    selectedWorkspaceID = workspace.id
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: isSelected ? "folder.fill" : "folder")
                            .foregroundStyle(isSelected ? LocalMLXTheme.accent : .secondary)
                            .frame(width: 22)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(workspace.name)
                                .font(.body.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text("\(workspace.documents.count) documents")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                    }
                    .padding(.vertical, 4)
                    #if os(iOS)
                    .frame(minHeight: 44)
                    #endif
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .listRowBackground(
                    RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.small, style: .continuous)
                        .fill(isSelected ? LocalMLXTheme.accentWash : Color.clear)
                )
                .contextMenu {
                    Button("Rename Workspace…", systemImage: "pencil") {
                        onRename(workspace)
                    }
                    Divider()
                    Button("Remove Workspace", systemImage: "trash", role: .destructive) {
                        onRemove(workspace)
                    }
                }
            }
        }
        .listStyle(.sidebar)
    }
}
