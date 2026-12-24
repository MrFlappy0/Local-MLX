import SwiftUI

/// iCloud state at a glance; tapping syncs now.
struct SyncStatusButton: View {
    let coordinator: AppCoordinator

    var body: some View {
        Button {
            Task { await coordinator.sync.syncNow() }
        } label: {
            Image(systemName: symbol)
                .symbolEffect(.rotate, isActive: coordinator.sync.isSyncing)
                .foregroundStyle(coordinator.sync.error == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(LocalMLXTheme.warningTint))
                .contentTransition(.symbolEffect(.replace))
                #if os(iOS)
                .localMLXTouchTarget()
                #else
                .frame(minWidth: 32, minHeight: 32)
                .contentShape(Rectangle())
                #endif
        }
        .buttonStyle(.plain)
        .disabled(coordinator.sync.isSyncing)
        .help(Text(verbatim: status))
        .accessibilityLabel("Sync with iCloud")
        .accessibilityValue(status)
    }

    private var symbol: String {
        if coordinator.sync.isSyncing { return "arrow.triangle.2.circlepath" }
        return coordinator.sync.error == nil ? "checkmark.icloud" : "exclamationmark.icloud"
    }

    private var status: String {
        if coordinator.sync.isSyncing { return localizedString("Syncing…") }
        if let error = coordinator.sync.error { return error }
        if let date = coordinator.sync.lastSyncDate {
            return localizedString("Synced \(date.formatted(.relative(presentation: .named).locale(AppLanguage.locale)))")
        }
        return localizedString("Not synced yet")
    }
}
