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

extension View {
    /// Lets the avatars inside watch the Mac or iPad pointer.
    func tracksPointer() -> some View {
        modifier(PointerTracker())
    }
}

/// The avatar, turning its eyes and head toward the pointer.
struct PointerFollowingAvatar: View {
    var size: CGFloat
    var mood: AvatarMood = .idle

    @Environment(\.pointerLocation) private var pointer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var center = CGPoint.zero

    var body: some View {
        LocalMLXAvatar(
            size: size,
            mood: mood,
            isAnimated: scenePhase == .active,
            gaze: reduceMotion ? .zero : Self.gaze(from: center, to: pointer)
        )
        .onGeometryChange(for: CGPoint.self) { proxy in
            let frame = proxy.frame(in: .global)
            return CGPoint(x: frame.midX, y: frame.midY)
        } action: { center = $0 }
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
