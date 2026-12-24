import SwiftUI
import WidgetKit

/// New Chat from Control Center, the Lock Screen or the Action button.
struct LocalMLXNewChatControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "LocalMLXNewChatControl") {
            ControlWidgetButton(action: LocalMLXNewChatControlIntent()) {
                Label("New Chat", systemImage: "square.and.pencil")
            }
        }
        .displayName("New Chat")
        .description("Start a private chat in Local MLX.")
    }
}
