import SwiftUI

/// iCloud availability, last sync and the manual sync action.
struct ConversationHistorySyncStatus: View {
    let coordinator: AppCoordinator
    let onSynced: () async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    statusInfo
                    Spacer(minLength: 8)
                    syncButton
                }
                VStack(alignment: .leading, spacing: 8) {
                    statusInfo
                    syncButton
                }
            }

            if let syncError = coordinator.sync.error {
                LocalMLXInlineNotice(
                    tone: .error,
                    title: "iCloud Sync Issue",
                    message: syncError,
                    actionTitle: "Retry",
                    onAction: {
                        Task { await sync() }
                    }
                )
            }
        }
    }

    private var statusInfo: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                switch coordinator.sync.availability {
                case .available:
                    LocalMLXStatusPill(title: "iCloud Connected", symbol: "icloud.and.arrow.up", tint: LocalMLXTheme.successTint)
                case .signedOut:
                    LocalMLXStatusPill(title: "iCloud Signed Out", symbol: "icloud.slash", tint: LocalMLXTheme.warningTint)
                case .containerUnavailable:
                    LocalMLXStatusPill(title: "iCloud Unavailable", symbol: "icloud.slash", tint: LocalMLXTheme.warningTint)
                }

                if let syncedAt = coordinator.sync.lastSyncDate {
                    Text(syncedAt, format: .dateTime.hour().minute())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if let syncMessage = coordinator.sync.lastMessage {
                Text(syncMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var syncButton: some View {
        Button {
            Task { await sync() }
        } label: {
            if coordinator.sync.isSyncing {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Syncing…")
                }
            } else {
                Label("Sync Now", systemImage: "arrow.triangle.2.circlepath")
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .disabled(coordinator.sync.isSyncing)
    }

    private func sync() async {
        await coordinator.sync.syncNow()
        await onSynced()
    }
}
