import SwiftUI

/// The iCloud sync sections. Shown on the Storage & iCloud page.
struct ICloudSettingsSections: View {
    let coordinator: AppCoordinator?
    let onOpenHistory: () -> Void

    @AppStorage(ICloudSyncPreferenceKeys.enabled) private var isEnabled = false
    @AppStorage(ICloudSyncPreferenceKeys.skills) private var syncsSkills = false
    @AppStorage(ICloudSyncPreferenceKeys.preferences) private var syncsPreferences = false

    @AppStorage(ICloudSyncPreferenceKeys.memory) private var syncsMemory = false

    private var sync: ICloudSyncController? { coordinator?.sync }

    var body: some View {
        Group {
            if let sync {
                Section {
                    ICloudSyncStatusCard(sync: sync, isEnabled: isEnabled)
                }
                notices(for: sync)
            }

            Section {
                Toggle(isOn: $isEnabled) {
                    Label("Sync with iCloud Drive", systemImage: "arrow.triangle.2.circlepath.icloud")
                        .labelStyle(.settingsRow)
                }
                .onChange(of: isEnabled) { _, _ in syncNow() }
                .task { await sync?.refreshAvailability() }

                Toggle(isOn: $syncsSkills) {
                    Label("My skills", systemImage: "square.stack.3d.up")
                        .labelStyle(.settingsRow)
                }
                .disabled(!isEnabled)
                .onChange(of: syncsSkills) { _, _ in syncNow() }

                Toggle(isOn: $syncsMemory) {
                    Label("Memory", systemImage: "brain")
                        .labelStyle(.settingsRow)
                }
                .disabled(!isEnabled)
                .onChange(of: syncsMemory) { _, _ in syncNow() }

                Toggle(isOn: $syncsPreferences) {
                    Label("Appearance, language and chat preferences", systemImage: "slider.horizontal.3")
                        .labelStyle(.settingsRow)
                }
                .disabled(!isEnabled)
                .onChange(of: syncsPreferences) { _, _ in syncNow() }
            } header: {
                Text("What to sync")
            } footer: {
                Text("Conversations, projects, pins and custom prompts are always included. Model weights, API keys, MCP servers and document workspaces never leave this device.")
            }

            if let sync, !sync.history.isEmpty {
                Section("Recent activity") {
                    ForEach(sync.history.prefix(5)) { record in
                        LabeledContent {
                            Text(record.date, format: .dateTime.month(.abbreviated).day().hour().minute())
                                .font(LocalMLXTheme.Typography.metadata)
                                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                        } label: {
                            Label(
                                ICloudSyncController.describe(record),
                                systemImage: record.imported > 0 ? "arrow.down.circle" : record.uploaded > 0 ? "arrow.up.circle" : "checkmark.circle"
                            )
                            .labelStyle(.settingsRow)
                        }
                    }
                }
            }

            Section {
                DisclosureGroup("Diagnostics") {
                    LabeledContent("Container ID") {
                        Text(iCloudConversationSyncService.containerIdentifier)
                            .font(.caption.monospaced())
                            .foregroundStyle(LocalMLXTheme.Ink.secondary)
                            .textSelection(.enabled)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func notices(for sync: ICloudSyncController) -> some View {
        if sync.lastConflictCount > 0 || sync.error != nil {
            Section {
                if sync.lastConflictCount > 0 {
                    LocalMLXInlineNotice(
                        tone: .warning,
                        title: "Sync Conflict Copies Created",
                        message: localizedString("\(sync.lastConflictCount) divergent edit(s) were preserved as conflict copies in History."),
                        actionTitle: "Open History",
                        onAction: onOpenHistory
                    )
                }
                if let error = sync.error {
                    LocalMLXInlineNotice(
                        tone: .error,
                        title: "iCloud Sync Error",
                        message: error,
                        actionTitle: "Retry",
                        onAction: { syncNow() }
                    )
                }
            }
        }
    }

    private func syncNow() {
        Task { await sync?.syncIfEnabled() }
    }
}

/// The state of sync in one sentence, with the manual action beside it.
private struct ICloudSyncStatusCard: View {
    let sync: ICloudSyncController
    let isEnabled: Bool

    var body: some View {
        VStack(spacing: LocalMLXTheme.Spacing.md) {
            Image(systemName: symbol)
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(tint)
                .symbolEffect(.pulse, isActive: sync.isSyncing || sync.isWaitingForDownloads)
                .contentTransition(.symbolEffect(.replace))
                .frame(height: 48)
                .accessibilityHidden(true)

            VStack(spacing: 3) {
                Text(title)
                    .font(.headline)
                detail
                    .font(.callout)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                    .multilineTextAlignment(.center)
            }

            if isEnabled {
                Button("Sync Now") {
                    Task { await sync.syncNow() }
                }
                .localMLXProminentButton()
                .buttonBorderShape(.capsule)
                .disabled(sync.isSyncing)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, LocalMLXTheme.Spacing.sm)
    }

    private var symbol: String {
        if !isEnabled { return "icloud.slash" }
        if sync.availability != .available { return "exclamationmark.icloud" }
        if sync.isSyncing { return "arrow.triangle.2.circlepath.icloud" }
        if sync.isWaitingForDownloads { return "icloud.and.arrow.down" }
        return sync.error == nil ? "checkmark.icloud" : "exclamationmark.icloud"
    }

    private var tint: Color {
        if !isEnabled { return LocalMLXTheme.Ink.secondary }
        if sync.availability != .available || sync.error != nil { return LocalMLXTheme.warningTint }
        return sync.isSyncing || sync.isWaitingForDownloads ? LocalMLXTheme.accent : LocalMLXTheme.successTint
    }

    private var title: LocalizedStringKey {
        if !isEnabled { return "Sync is off" }
        switch sync.availability {
        case .signedOut: return "Sign In Required"
        case .containerUnavailable: return "iCloud Container Unavailable"
        case .available: break
        }
        if sync.isSyncing { return "Syncing…" }
        if sync.isWaitingForDownloads { return "Downloading from iCloud…" }
        if sync.error != nil { return "Sync needs attention" }
        return sync.lastSyncDate == nil ? "Ready to sync" : "Up to date"
    }

    @ViewBuilder
    private var detail: some View {
        if !isEnabled {
            Text("Your conversations stay on this device only.")
        } else if sync.availability == .signedOut {
            Text("Sign in to iCloud in System Settings on this device to sync conversations across your Apple devices.")
        } else if sync.availability == .containerUnavailable {
            Text("Check that iCloud Drive is turned on for this Apple Account.")
        } else if let date = sync.lastSyncDate {
            VStack(spacing: 2) {
                Text("Last sync \(Text(date, format: .relative(presentation: .named)))")
                if let count = sync.conversationCount {
                    Text("\(count) conversations on this device")
                }
            }
        } else {
            Text("Changes are sent and received automatically.")
        }
    }
}
