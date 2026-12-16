#if os(macOS)
import SwiftUI

struct MacOSRootView<SidebarContent: View, DetailContent: View>: View {
    @Bindable var coordinator: AppCoordinator
    @ViewBuilder let sidebarContent: () -> SidebarContent
    @ViewBuilder let detailContent: (AppSection?) -> DetailContent

    var body: some View {
        NavigationSplitView {
            sidebarContent()
                .navigationTitle("Local MLX")
        } detail: {
            detailContent(coordinator.selectedSection)
        }
        .navigationSplitViewStyle(.balanced)
    }
}
#endif
