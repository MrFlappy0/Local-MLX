import SwiftUI

struct GeneralSettingsPage: View {
    let coordinator: AppCoordinator?
    let onOpenModels: () -> Void
    let onOpenHistory: () -> Void
    let onOpenGeneration: () -> Void
    let onOpenLocalAPI: () -> Void

    @AppStorage(LocalMLXPreferenceKeys.showMenuBarExtra) private var showMenuBarExtra = true

    var body: some View {
        Form {
            #if DEBUG
            Section {
                DebugPerformanceBanner()
            }
            #endif

            #if os(macOS)
            Section {
                Toggle(isOn: $showMenuBarExtra) {
                    Label("Show Local MLX in menu bar", systemImage: "menubar.rectangle")
                        .labelStyle(.settingsRow)
                }
            } header: {
                Text("Menu Bar")
            } footer: {
                Text("Displays GPU memory, decode speed, and quick prompt entry from the macOS menu bar.")
            }
            #endif

            Section("Workspaces & Shortcuts") {
                SettingsNavigationRow(title: "Manage Installed Models…", symbol: "square.stack.3d.up", action: onOpenModels)
                SettingsNavigationRow(title: "Conversation History & Backups…", symbol: "clock.arrow.circlepath", action: onOpenHistory)
                SettingsNavigationRow(title: "Generation Defaults…", symbol: "slider.horizontal.3", action: onOpenGeneration)
                SettingsNavigationRow(title: "Loopback Local API…", symbol: "network", action: onOpenLocalAPI)
            }

            if let coordinator {
                Section {
                    SettingsNavigationRow(title: "Open Introduction Guide", symbol: "questionmark.circle") {
                        coordinator.isFirstLaunchPresentationPresented = true
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}
