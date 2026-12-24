#if os(macOS)
import AppKit

/// "Ask Local MLX" in the Services menu of other apps: the selection lands in the composer, unsent.
@MainActor
final class MacTextService: NSObject {
    static let maxLength = 20_000
    private let coordinator: AppCoordinator

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    @objc func askLocalMLX(
        _ pasteboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        let text = (pasteboard.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        coordinator.selectedSection = .chat
        coordinator.pendingPromptDraft = String(text.prefix(Self.maxLength))
        if !MainWindowPresenter.bringToFront(), let url = URL(string: "localmlx://chat") {
            NSWorkspace.shared.open(url)
        }
    }
}
#endif
