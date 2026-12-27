import SwiftUI
import WidgetKit

/// A voice conversation from Control Center, the Lock Screen or the Action button.
struct LocalMLXTalkControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "LocalMLXTalkControl") {
            ControlWidgetButton(action: LocalMLXTalkIntent()) {
                Label("Talk", systemImage: "waveform")
            }
        }
        .displayName("Start Voice Conversation")
        .description("Talk with your local model in Local MLX.")
    }
}
