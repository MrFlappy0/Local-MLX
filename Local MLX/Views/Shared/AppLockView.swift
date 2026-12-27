import Combine
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

extension View {
    /// Hides the window this view is in, sheets included, while the app is locked.
    func appLockGate(_ lock: AppLock = .shared) -> some View {
        modifier(AppLockGate(lock: lock))
    }
}

private struct AppLockGate: ViewModifier {
    let lock: AppLock

    @Environment(\.scenePhase) private var scenePhase

    private var isCovered: Bool {
        #if os(iOS)
        // Also covers the app switcher. The system prompt itself makes the scene inactive.
        lock.isLocked || (lock.isEnabled && scenePhase != .active && !lock.isAuthenticating)
        #else
        lock.isLocked
        #endif
    }

    func body(content: Content) -> some View {
        content
            .disabled(lock.isLocked)
            .accessibilityHidden(isCovered)
            // Covers the first frame; the window cover below also hides sheets.
            .overlay {
                if isCovered {
                    AppLockView(lock: lock)
                }
            }
            .background {
                AppLockWindowCover(lock: lock, isCovered: isCovered)
                    .accessibilityHidden(true)
            }
    }
}

/// The opaque screen over the app, with the Unlock button while locked.
struct AppLockView: View {
    let lock: AppLock

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            if lock.isLocked {
                Text("Local MLX is locked")
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.center)
                if !lock.canAuthenticate {
                    Text("Set a passcode or password on this device to unlock Local MLX.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                Button("Unlock") {
                    let reason = localizedString("Unlock Local MLX", locale: locale)
                    Task { await lock.unlock(reason: reason) }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(lock.isAuthenticating)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(background, ignoresSafeAreaEdges: .all)
        .contentShape(.rect)
        .onAppear(perform: promptIfActive)
        .onReceive(NotificationCenter.default.publisher(for: Self.didBecomeActive)) { _ in
            promptIfActive()
        }
        .onChange(of: lock.isLocked) { _, _ in promptIfActive() }
        .onChange(of: lock.isScreenLocked) { _, _ in promptIfActive() }
    }

    private var background: Color {
        #if os(macOS)
        Color(nsColor: .windowBackgroundColor)
        #else
        Color(uiColor: .systemBackground)
        #endif
    }

    private static var didBecomeActive: Notification.Name {
        #if os(macOS)
        NSApplication.didBecomeActiveNotification
        #else
        UIApplication.didBecomeActiveNotification
        #endif
    }

    private func promptIfActive() {
        #if os(macOS)
        let isActive = NSApplication.shared.isActive && !NSApplication.shared.isHidden
        #else
        let isActive = UIApplication.shared.applicationState == .active
        #endif
        // Unit tests host the app and must never show a system prompt.
        guard isActive, ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        let reason = localizedString("Unlock Local MLX", locale: locale)
        Task { await lock.unlockAutomatically(reason: reason) }
    }
}

#if os(iOS)
/// Puts the lock screen in a window of its own, above sheets and full-screen covers.
private struct AppLockWindowCover: UIViewRepresentable {
    let lock: AppLock
    let isCovered: Bool

    func makeUIView(context: Context) -> AppLockAnchorView {
        AppLockAnchorView()
    }

    func updateUIView(_ view: AppLockAnchorView, context: Context) {
        view.content = AnyView(
            AppLockView(lock: lock)
                .environment(\.locale, context.environment.locale)
                .environment(\.layoutDirection, context.environment.layoutDirection)
        )
        view.interfaceStyle = context.environment.colorScheme == .dark ? .dark : .light
        view.takesFocus = lock.isLocked
        view.isCovered = isCovered
        view.apply()
    }

    static func dismantleUIView(_ view: AppLockAnchorView, coordinator: ()) {
        view.isCovered = false
        view.apply()
    }
}

private final class AppLockAnchorView: UIView {
    var content = AnyView(EmptyView())
    var interfaceStyle = UIUserInterfaceStyle.unspecified
    var takesFocus = false
    var isCovered = false

    /// Kept because the view leaves its window while a full-screen cover is up.
    private weak var scene: UIWindowScene?
    private weak var previousKeyWindow: UIWindow?
    private var cover: UIWindow?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if let windowScene = window?.windowScene {
            scene = windowScene
        }
        apply()
    }

    func apply() {
        guard isCovered else {
            guard let cover else { return }
            let wasKey = cover.isKeyWindow
            cover.isHidden = true
            self.cover = nil
            if wasKey {
                previousKeyWindow?.makeKey()
            }
            return
        }
        guard let scene else { return }
        let cover = cover ?? UIWindow(windowScene: scene)
        if let host = cover.rootViewController as? UIHostingController<AnyView> {
            host.rootView = content
        } else {
            let host = UIHostingController(rootView: content)
            host.view.accessibilityViewIsModal = true
            cover.rootViewController = host
            cover.windowLevel = .alert + 1
        }
        cover.overrideUserInterfaceStyle = interfaceStyle
        cover.isHidden = false
        self.cover = cover

        // Takes the keyboard away from the app underneath.
        if takesFocus, !cover.isKeyWindow {
            previousKeyWindow = scene.keyWindow
            for window in scene.windows where window !== cover {
                window.endEditing(true)
            }
            cover.makeKey()
        }
    }
}
#else
/// Puts the lock screen over the whole window, toolbar included, and over its sheets and popovers.
private struct AppLockWindowCover: NSViewRepresentable {
    let lock: AppLock
    let isCovered: Bool

    func makeNSView(context: Context) -> AppLockAnchorView {
        AppLockAnchorView()
    }

    func updateNSView(_ view: AppLockAnchorView, context: Context) {
        view.content = AnyView(
            AppLockView(lock: lock)
                .environment(\.locale, context.environment.locale)
                .environment(\.layoutDirection, context.environment.layoutDirection)
        )
        view.isCovered = isCovered
        view.apply()
    }

    static func dismantleNSView(_ view: AppLockAnchorView, coordinator: ()) {
        view.isCovered = false
        view.apply()
    }
}

private final class AppLockCoverView: NSHostingView<AnyView> {}

private final class AppLockAnchorView: NSView {
    var content = AnyView(EmptyView())
    var isCovered = false

    private let covers = NSHashTable<AppLockCoverView>.weakObjects()
    private var observer: (any NSObjectProtocol)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        apply()
    }

    func apply() {
        guard isCovered, let window else {
            if let observer {
                NotificationCenter.default.removeObserver(observer)
            }
            observer = nil
            for cover in covers.allObjects {
                cover.removeFromSuperview()
            }
            covers.removeAllObjects()
            return
        }
        cover(window)
        var sheet = window.attachedSheet
        while let current = sheet {
            cover(current)
            sheet = current.attachedSheet
        }
        for child in window.childWindows ?? [] {
            cover(child)
        }
        guard observer == nil else { return }
        // Sheets and popovers opened while locked, by a link for example, are covered as they appear.
        observer = NotificationCenter.default.addObserver(
            forName: NSWindow.didUpdateNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let updated = notification.object as? NSWindow else { return }
            let identifier = ObjectIdentifier(updated)
            MainActor.assumeIsolated { self?.coverIfOwned(identifier) }
        }
    }

    private func coverIfOwned(_ identifier: ObjectIdentifier) {
        guard isCovered, let window,
              let updated = NSApplication.shared.windows.first(where: { ObjectIdentifier($0) == identifier }),
              sequence(first: updated, next: { $0.sheetParent ?? $0.parent }).contains(where: { $0 === window })
        else { return }
        cover(updated)
    }

    private func cover(_ target: NSWindow) {
        guard let frameView = target.contentView?.superview else { return }
        let cover: AppLockCoverView
        if let existing = frameView.subviews.compactMap({ $0 as? AppLockCoverView }).first {
            cover = existing
        } else {
            cover = AppLockCoverView(rootView: content)
            cover.sizingOptions = []
            cover.frame = frameView.bounds
            cover.autoresizingMask = [.width, .height]
            frameView.addSubview(cover, positioned: .above, relativeTo: nil)
            covers.add(cover)
        }
        // Typing must not reach a field under the cover.
        if let responder = target.firstResponder as? NSView, !responder.isDescendant(of: cover) {
            target.makeFirstResponder(nil)
        }
    }
}
#endif

private struct PreviewAuthenticator: DeviceAuthenticating {
    func isAvailable() -> Bool { true }
    func authenticate(reason: String) async -> Bool { false }
}

#Preview("App Lock") {
    AppLockView(lock: AppLock(authenticator: PreviewAuthenticator(), isEnabled: true))
}
