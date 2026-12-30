import SwiftUI

struct ChatGenerationSettingsPage: View {
    let coordinator: AppCoordinator?
    let onOpenGeneration: () -> Void

    var body: some View {
        if let coordinator {
            GenerationSettingsView(store: coordinator.generationSettings, isEmbeddedInSettings: true)
        } else {
            SettingsForm {
                Section("Generation") {
                    SettingsNavigationRow(title: "Open Generation Settings…", symbol: "slider.horizontal.3", action: onOpenGeneration)
                }
            }
        }
    }
}
