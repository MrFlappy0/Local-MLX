import SwiftUI

struct LocalAPISettingsPage: View {
    let coordinator: AppCoordinator?
    let onOpenLocalAPI: () -> Void

    var body: some View {
        if let coordinator {
            LocalAPIServerSettingsView(server: coordinator.localAPIServer, isEmbeddedInSettings: true)
        } else {
            SettingsForm {
                Section("Local API") {
                    SettingsNavigationRow(title: "Open Local API Settings…", symbol: "network", action: onOpenLocalAPI)
                }
            }
        }
    }
}
