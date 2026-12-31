import SwiftUI

/// A full-width row: sidebar entries and panel actions. The current one is neutral, not blue.
struct GaugeRowButtonStyle: ButtonStyle {
    var isSelected = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(GaugeRowLabelStyle())
            .foregroundStyle(LocalMLXTheme.Ink.primary)
            .frame(maxWidth: .infinity, minHeight: LocalMLXTheme.Metrics.rowHeight, alignment: .leading)
            .padding(.horizontal, LocalMLXTheme.Metrics.rowPadding)
            .modifier(GaugeInteractionFill(
                shape: .rect(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous),
                rest: isSelected ? LocalMLXTheme.Surface.selection : .clear,
                isPressed: configuration.isPressed
            ))
    }
}

/// An icon alone, in the composer, under a message or in a header. Give the label its title:
/// VoiceOver reads it.
struct GaugeIconButtonStyle: ButtonStyle {
    var isActive = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .foregroundStyle(isActive ? LocalMLXTheme.accent : LocalMLXTheme.Ink.secondary)
            .frame(minWidth: LocalMLXTheme.Metrics.iconButton, minHeight: LocalMLXTheme.Metrics.iconButton)
            .modifier(GaugeInteractionFill(
                shape: .rect(cornerRadius: LocalMLXTheme.Radius.control, style: .continuous),
                rest: isActive ? LocalMLXTheme.accentWash : .clear,
                isPressed: configuration.isPressed
            ))
    }
}

/// A short text or readout in a strip, with an optional icon.
struct GaugeChipButtonStyle: ButtonStyle {
    var isActive = false
    /// Keeps a chip visible as one while it is off, where it stands alone rather than in a strip.
    var isFramed = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(LocalMLXTheme.Typography.metadata)
            .foregroundStyle(isActive ? LocalMLXTheme.accent : LocalMLXTheme.Ink.secondary)
            .padding(.horizontal, LocalMLXTheme.Spacing.sm)
            .frame(minHeight: LocalMLXTheme.Metrics.readoutHeight - 8)
            .modifier(GaugeInteractionFill(
                shape: .rect(cornerRadius: LocalMLXTheme.Spacing.sm, style: .continuous),
                rest: isActive ? LocalMLXTheme.accentWash : isFramed ? LocalMLXTheme.Surface.well : .clear,
                isPressed: configuration.isPressed
            ))
            #if os(iOS)
            .frame(minHeight: LocalMLXTheme.Metrics.readoutHeight)
            .contentShape(.rect)
            #endif
    }
}

extension ButtonStyle where Self == GaugeRowButtonStyle {
    static func gaugeRow(isSelected: Bool = false) -> GaugeRowButtonStyle { GaugeRowButtonStyle(isSelected: isSelected) }
}

extension ButtonStyle where Self == GaugeIconButtonStyle {
    static var gaugeIcon: GaugeIconButtonStyle { GaugeIconButtonStyle() }
    static func gaugeIcon(isActive: Bool) -> GaugeIconButtonStyle { GaugeIconButtonStyle(isActive: isActive) }
}

extension ButtonStyle where Self == GaugeChipButtonStyle {
    static var gaugeChip: GaugeChipButtonStyle { GaugeChipButtonStyle() }
    static func gaugeChip(isActive: Bool) -> GaugeChipButtonStyle { GaugeChipButtonStyle(isActive: isActive) }
    static func gaugeFilterChip(isActive: Bool) -> GaugeChipButtonStyle {
        GaugeChipButtonStyle(isActive: isActive, isFramed: true)
    }
}

/// Rest, hover, pressed and disabled, the same for the three styles.
private struct GaugeInteractionFill<S: InsettableShape>: ViewModifier {
    let shape: S
    let rest: Color
    let isPressed: Bool

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .opacity(isEnabled ? 1 : 0.45)
            .background {
                shape.fill(rest)
                shape.fill(LocalMLXTheme.Ink.primary.opacity(highlight))
            }
            .contentShape(shape)
            #if os(macOS)
            .contentShape(.focusEffect, shape)
            #endif
            .onHover { isHovered = $0 }
            .animation(
                LocalMLXTheme.Motion.resolved(LocalMLXTheme.Motion.quick, reduceMotion: reduceMotion),
                value: highlight
            )
    }

    private var highlight: Double {
        guard isEnabled else { return 0 }
        return isPressed ? 0.10 : isHovered ? 0.05 : 0
    }
}

/// Keeps the titles of a column aligned whatever the width of their symbols.
struct GaugeRowLabelStyle: LabelStyle {
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 20

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: LocalMLXTheme.Spacing.sm) {
            configuration.icon
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .frame(width: iconWidth)
            configuration.title
                .lineLimit(1)
        }
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 4) {
        Button("New Chat", systemImage: "square.and.pencil") {}
            .buttonStyle(.gaugeRow())
        Button("Models", systemImage: "square.stack.3d.up") {}
            .buttonStyle(.gaugeRow(isSelected: true))
        HStack {
            Button("Copy", systemImage: "doc.on.doc") {}
                .buttonStyle(.gaugeIcon)
            Button("Web Search", systemImage: "globe") {}
                .buttonStyle(.gaugeIcon(isActive: true))
            Button("Skills") {}
                .buttonStyle(.gaugeChip)
            Button("Skills") {}
                .buttonStyle(.gaugeChip)
                .disabled(true)
        }
    }
    .padding()
    .frame(width: 252)
    .background(LocalMLXTheme.Surface.sidebar)
}
