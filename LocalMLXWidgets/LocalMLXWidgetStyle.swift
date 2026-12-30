import SwiftUI
import WidgetKit

enum LocalMLXWidgetStyle {
    /// Same blue as the app accent.
    static let accent = GaugePalette.accent.color
    static let cornerRadius: CGFloat = 10
}

/// The Gauge inks and fills in full colour; the system's own styles where a widget is tinted or
/// vibrant and only opacity survives.
nonisolated struct WidgetInk: ShapeStyle {
    enum Role {
        case primary, secondary, well
    }

    let role: Role

    static let primary = WidgetInk(role: .primary)
    static let secondary = WidgetInk(role: .secondary)
    /// The neutral fill of a button.
    static let well = WidgetInk(role: .well)

    func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
        let isFullColor = environment.widgetRenderingMode == .fullColor
        return switch role {
        case .primary: isFullColor ? AnyShapeStyle(GaugePalette.ink.color) : AnyShapeStyle(.primary)
        case .secondary: isFullColor ? AnyShapeStyle(GaugePalette.inkSecondary.color) : AnyShapeStyle(.secondary)
        case .well: isFullColor ? AnyShapeStyle(GaugePalette.well.color) : AnyShapeStyle(.fill.secondary)
        }
    }
}
