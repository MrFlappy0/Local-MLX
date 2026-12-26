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
        guard let text = selection(in: pasteboard) else { return }
        coordinator.selectedSection = .chat
        coordinator.pendingPromptDraft = text
        MainWindowPresenter.show()
    }

    @objc func summarizeSelection(
        _ pasteboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        perform(.summarize, on: pasteboard)
    }

    @objc func rewriteSelection(
        _ pasteboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        perform(.rewrite, on: pasteboard)
    }

    @objc func translateSelection(
        _ pasteboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        perform(.translate, on: pasteboard)
    }

    /// Choosing one of these is the request to answer: it is sent, in a chat of its own.
    private func perform(_ action: QuickTextAction, on pasteboard: NSPasteboard) {
        guard let text = selection(in: pasteboard) else { return }
        MainWindowPresenter.show()
        Task {
            await coordinator.startNewConversation()
            await coordinator.sendQuickPromptFromMenuBar(action.prompt(for: text))
        }
    }

    private func selection(in pasteboard: NSPasteboard) -> String? {
        let text = (pasteboard.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : String(text.prefix(Self.maxLength))
    }
}
#endif
