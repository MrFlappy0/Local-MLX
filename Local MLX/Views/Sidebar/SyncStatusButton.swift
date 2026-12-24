import SwiftUI

/// iCloud state at a glance; tapping syncs now.
struct SyncStatusButton: View {
    let coordinator: AppCoordinator

    var body: some View {
        Button {
            Task { await coordinator.syncICloudNow() }
        } label: {
            Image(systemName: symbol)
                .symbolEffect(.rotate, isActive: coordinator.isSyncingICloud)
                .foregroundStyle(coordinator.iCloudSyncError == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(LocalMLXTheme.warningTint))
                .contentTransition(.symbolEffect(.replace))
                .frame(minWidth: 32, minHeight: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(coordinator.isSyncingICloud)
        .help(Text(verbatim: status))
        .accessibilityLabel("Sync with iCloud")
        .accessibilityValue(status)
    }

    private var symbol: String {
        if coordinator.isSyncingICloud { return "arrow.triangle.2.circlepath" }
        return coordinator.iCloudSyncError == nil ? "checkmark.icloud" : "exclamationmark.icloud"
    }

    private var status: String {
        if coordinator.isSyncingICloud { return String(localized: "Syncing…") }
        if let error = coordinator.iCloudSyncError { return error }
        if let date = coordinator.lastICloudSyncDate {
            return String(localized: "Synced \(date.formatted(.relative(presentation: .named)))")
        }
        return String(localized: "Not synced yet")
    }
}
