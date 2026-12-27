import SwiftUI

/// The coloured tile that makes each settings destination recognisable at a glance.
struct SettingsIconTile: View {
    let destination: SettingsDestination
    var scale: CGFloat = 1
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 28

    var body: some View {
        Image(systemName: destination.symbol)
            .font(.system(size: side * scale * 0.52, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: side * scale, height: side * scale)
            .background(destination.tint.gradient, in: .rect(cornerRadius: side * scale * 0.28))
            .accessibilityHidden(true)
    }
}

extension SettingsDestination {
    var tint: Color {
        switch self {
        case .category(let category):
            switch category {
            case .general, .modelDefaults: .gray
            case .appearance: .pink
            case .chatAndGeneration: .blue
            case .performance: .orange
            case .storage: .brown
            case .iCloud: .cyan
            case .skills: .purple
            case .voice: .orange
            case .memory: .indigo
            case .webSearch: .cyan
            case .mcp: .teal
            case .localAPI: .green
            case .privacy: .blue
            }
        case .section(.discover): .orange
        case .section(.models): .purple
        case .section(.documents): .mint
        case .section: .gray
        }
    }
}
