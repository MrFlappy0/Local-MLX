import SwiftUI
import WidgetKit

@main
struct LocalMLXWidgetsBundle: WidgetBundle {
    var body: some Widget {
        LocalMLXStatusWidget()
        LocalMLXNewChatControl()
        LocalMLXTalkControl()
        #if os(iOS)
        LocalMLXLockScreenWidget()
        #endif
        #if os(iOS) && canImport(ActivityKit)
        LocalMLXLiveActivityWidget()
        #endif
    }
}
