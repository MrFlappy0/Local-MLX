import SwiftUI

extension EnvironmentValues {
    /// Where the pointer is, in global coordinates, inside a view marked `tracksPointer()`.
    @Entry var pointerLocation: CGPoint?
}

private struct PointerTracker: ViewModifier {
    @State private var location: CGPoint?

    func body(content: Content) -> some View {
        content
            .environment(\.pointerLocation, location)
            .onContinuousHover(coordinateSpace: .global) { phase in
                switch phase {
                case .active(let point): location = point
                case .ended: location = nil
                }
            }
    }
}

private struct TouchTracker: ViewModifier {
    @State private var location: CGPoint?

    func body(content: Content) -> some View {
        content
            .environment(\.pointerLocation, location)
            // Simultaneous, so buttons and scrolling keep working under the finger.
            .simultaneousGesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { location = $0.location }
                    .onEnded { _ in location = nil }
            )
    }
}

extension View {
    /// Lets the avatars inside watch the Mac or iPad pointer.
    func tracksPointer() -> some View {
        modifier(PointerTracker())
    }

    /// Lets the avatars inside watch a finger on the screen.
    func followsTouch() -> some View {
        modifier(TouchTracker())
    }
}

/// The avatar, turning its eyes and head toward the pointer.
struct PointerFollowingAvatar: View {
    var size: CGFloat
    var mood: AvatarMood = .idle
    var level: Double?
    var charge: Double?
    var style: AvatarStyle?

    @Environment(\.pointerLocation) private var pointer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// False in a Mac window that is not in front; always true elsewhere.
    @Environment(\.appearsActive) private var appearsActive
    @State private var center = CGPoint.zero

    var body: some View {
        LocalMLXAvatar(
            size: size,
            mood: mood,
            isAnimated: isAnimated,
            gaze: reduceMotion ? .zero : Self.gaze(from: center, to: pointer),
            level: level,
            charge: charge,
            style: style
        )
        .onGeometryChange(for: CGPoint.self) { proxy in
            let frame = proxy.frame(in: .global)
            return CGPoint(x: frame.midX, y: frame.midY)
        } action: { center = $0 }
    }

    /// The motion redraws 30 times a second. The idle one stops when the window is not in front
    /// or the device is saving energy; a mood that reports activity keeps moving.
    private var isAnimated: Bool {
        guard scenePhase == .active else { return false }
        guard mood == .idle else { return true }
        return appearsActive
            && !ProcessInfo.processInfo.isLowPowerModeEnabled
            && !PlatformRuntimeMonitor.shared.isThermallyConstrained
    }

    /// Direction of the pointer, shorter than 1 while it is closer than `reach`.
    nonisolated static func gaze(from center: CGPoint, to pointer: CGPoint?, reach: CGFloat = 260) -> CGSize {
        guard let pointer else { return .zero }
        let x = (pointer.x - center.x) / reach
        let y = (pointer.y - center.y) / reach
        let length = max((x * x + y * y).squareRoot(), 1)
        return CGSize(width: x / length, height: y / length)
    }
}

#Preview {
    PointerFollowingAvatar(size: 120)
        .frame(width: 360, height: 300)
        .tracksPointer()
}
