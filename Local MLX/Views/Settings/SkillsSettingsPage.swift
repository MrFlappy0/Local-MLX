import SwiftUI

struct SkillsSettingsPage: View {
    let coordinator: AppCoordinator?

    var body: some View {
        SkillsCenterView(
            chatViewModel: coordinator?.chatViewModel,
            isEmbeddedInSettings: true
        )
    }
}
