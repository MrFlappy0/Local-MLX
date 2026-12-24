import SwiftUI
import WidgetKit

enum LocalMLXWidgetStyle {
    /// Same blue as the app accent.
    static let accent = Color(red: 0.16, green: 0.50, blue: 1.0)
}

@main
struct LocalMLXWidgetsBundle: WidgetBundle {
    var body: some Widget {
        LocalMLXStatusWidget()
        LocalMLXNewChatControl()
        #if os(iOS)
        LocalMLXLockScreenWidget()
        #endif
        #if os(iOS) && canImport(ActivityKit)
        LocalMLXLiveActivityWidget()
        #endif
    }
}
