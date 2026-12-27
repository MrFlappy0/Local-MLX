import SwiftUI

struct GeneralSettingsPage: View {
    let coordinator: AppCoordinator?
    let onOpenModels: () -> Void
    let onOpenHistory: () -> Void
    let onOpenGeneration: () -> Void
    let onOpenLocalAPI: () -> Void

    @AppStorage(LocalMLXPreferenceKeys.showMenuBarExtra) private var showMenuBarExtra = true
    #if os(macOS)
    @AppStorage(QuickAskShortcut.preferenceKey) private var quickAskShortcut = QuickAskShortcut.optionShiftSpace
    #else
    @AppStorage(LocalMLXPreferenceKeys.hapticsEnabled) private var hapticsEnabled = true
    #endif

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

            Section {
                Picker(selection: $quickAskShortcut) {
                    ForEach(QuickAskShortcut.allCases) { shortcut in
                        if let symbols = shortcut.symbols {
                            Text(verbatim: symbols).tag(shortcut)
                        } else {
                            Text("Off").tag(shortcut)
                        }
                    }
                } label: {
                    Label("Ask from any app", systemImage: "keyboard")
                        .labelStyle(.settingsRow)
                }
            } footer: {
                Text("Press the shortcut in any app to type a question for Local MLX. The app must be running.")
            }
            #else
            Section {
                Toggle(isOn: $hapticsEnabled) {
                    Label("Vibrations", systemImage: "iphone.radiowaves.left.and.right")
                        .labelStyle(.settingsRow)
                }
            } footer: {
                Text("A light tap when a reply starts and ends.")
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
                        #if os(iOS)
                        // On iPhone Settings is a sheet, and the guide cannot open above it.
                        coordinator.selectedSection = .chat
                        Task {
                            try? await Task.sleep(for: .milliseconds(600))
                            coordinator.isFirstLaunchPresentationPresented = true
                        }
                        #else
                        coordinator.isFirstLaunchPresentationPresented = true
                        #endif
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}
