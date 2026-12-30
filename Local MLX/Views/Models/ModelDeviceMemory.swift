import SwiftUI

/// What the Models screens need to show the live memory of this device.
struct ModelDeviceMemory {
    let viewModel: LocalChatViewModel
    let settings: GenerationSettings
    let onOpenRuntimeSettings: () -> Void
}

/// The device's memory bar at the top of a Models screen.
struct ModelDeviceMemoryHeader: View {
    let memory: ModelDeviceMemory
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        // Wider windows already show this bar at the foot of the sidebar.
        if horizontalSizeClass == .compact {
            DeviceMemoryFooter(
                viewModel: memory.viewModel,
                settings: memory.settings,
                onOpenRuntimeSettings: memory.onOpenRuntimeSettings
            )
        }
    }
}
