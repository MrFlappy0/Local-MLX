import SwiftUI

struct ICloudSettingsPage: View {
    let coordinator: AppCoordinator?
    let onOpenHistory: () -> Void

    @Environment(\.locale) private var locale
    @AppStorage("localMLX.iCloudSyncEnabled") private var iCloudSyncEnabled = false

    var body: some View {
        Form {
            Section("iCloud Conversation Sync") {
                Toggle(isOn: $iCloudSyncEnabled) {
                    Label("Sync conversations with iCloud Drive", systemImage: "arrow.triangle.2.circlepath.icloud")
                        .labelStyle(.settingsRow)
                }
                .onChange(of: iCloudSyncEnabled) { _, enabled in
                    if enabled, let coordinator {
                        Task { await coordinator.syncICloudNow() }
                    }
                }

                if let coordinator {
                    LabeledContent("Container Status") {
                        if coordinator.isSyncingICloud {
                            ProgressView().controlSize(.small)
                        } else {
                            switch coordinator.iCloudAvailability {
                            case .available:
                                LocalMLXStatusPill(
                                    title: "Connected",
                                    symbol: "icloud.and.arrow.up",
                                    tint: LocalMLXTheme.successTint
                                )
                            case .signedOut:
                                LocalMLXStatusPill(
                                    title: "Signed Out",
                                    symbol: "icloud.slash",
                                    tint: LocalMLXTheme.warningTint
                                )
                            case .containerUnavailable:
                                LocalMLXStatusPill(
                                    title: "Unavailable",
                                    symbol: "icloud.slash",
                                    tint: LocalMLXTheme.warningTint
                                )
                            }
                        }
                    }

                    LabeledContent("Container ID") {
                        Text(iCloudConversationSyncService.containerIdentifier)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }

                    if let lastSync = coordinator.lastICloudSyncDate {
                        LabeledContent("Last Sync") {
                            Text(lastSync, format: .dateTime.month(.abbreviated).day().hour().minute())
                                .font(LocalMLXTheme.Typography.metadata)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let message = coordinator.lastICloudSyncMessage {
                        LabeledContent("Last Summary", value: message)
                    }

                    if coordinator.iCloudAvailability == .signedOut {
                        LocalMLXInlineNotice(
                            tone: .warning,
                            title: "Sign In Required",
                            message: localizedString(
                                "Sign in to iCloud in System Settings on this device to sync conversations across your Apple devices.",
                                locale: locale
                            )
                        )
                    } else if coordinator.iCloudAvailability == .containerUnavailable {
                        LocalMLXInlineNotice(
                            tone: .warning,
                            title: "iCloud Container Unavailable",
                            message: localizedString(
                                "Container \(iCloudConversationSyncService.containerIdentifier) is unavailable on this build or Apple Account. Verify your Apple Account iCloud Drive settings and Xcode signing capability.",
                                locale: locale
                            )
                        )
                    }

                    if coordinator.lastICloudConflictCount > 0 {
                        LocalMLXInlineNotice(
                            tone: .warning,
                            title: "Sync Conflict Copies Created",
                            message: localizedString(
                                "\(coordinator.lastICloudConflictCount) divergent edit(s) were preserved as conflict copies in History.",
                                locale: locale
                            ),
                            actionTitle: "Open History",
                            onAction: onOpenHistory
                        )
                    }

                    if let error = coordinator.iCloudSyncError {
                        LocalMLXInlineNotice(
                            tone: .error,
                            title: "iCloud Sync Error",
                            message: error,
                            actionTitle: "Retry",
                            onAction: {
                                Task { await coordinator.syncICloudNow() }
                            }
                        )
                    }

                    Button("Sync Now") {
                        Task { await coordinator.syncICloudNow() }
                    }
                    .disabled(!iCloudSyncEnabled || coordinator.isSyncingICloud)
                }
            }

            Section("What Syncs vs. What Stays Local") {
                Text("Syncs conversations, deletion tombstones, titles, pinned flags, project labels, and custom prompts across your private iCloud Drive. Model weights, GPU caches, API keys, MCP secrets, and document workspaces stay strictly on this device.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .task {
            await coordinator?.refreshICloudAvailability()
        }
    }
}
