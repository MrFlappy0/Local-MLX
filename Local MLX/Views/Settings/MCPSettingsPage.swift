import SwiftUI

struct MCPSettingsPage: View {
    let coordinator: AppCoordinator?

    var body: some View {
        MCPIntegrationsView(
            selectedModelName: coordinator?.modelLibrary.selectedModel?.name,
            isEmbeddedInSettings: true,
            onRefreshChatTools: {
                await coordinator?.chatViewModel.refreshMCPTools()
            }
        )
    }
}
