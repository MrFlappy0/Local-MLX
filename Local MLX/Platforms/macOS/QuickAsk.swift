#if os(macOS)
import AppKit
import SwiftUI

/// A floating question field that opens over any app when the global shortcut is pressed.
@MainActor
final class QuickAskController {
    private let coordinator: AppCoordinator
    private var hotKey: GlobalHotKey?
    private var registered: QuickAskShortcut?
    private var panel: QuickAskPanel?
    private var defaultsObserver: NSObjectProtocol?

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    /// Registers the chosen shortcut and follows later changes made in Settings.
    func start() {
        hotKey = GlobalHotKey { [weak self] in self?.toggle() }
        applyShortcut()
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.applyShortcut() }
        }
    }

    private func applyShortcut() {
        let shortcut = QuickAskShortcut.stored()
        guard shortcut != registered else { return }
        registered = shortcut
        hotKey?.register(shortcut)
    }

    private func toggle() {
        // The floating panel would be a way around the app lock, so the main window opens instead.
        if AppLock.shared.isEnabled {
            close()
            MainWindowPresenter.show()
        } else if let panel, panel.isVisible {
            close()
        } else {
            show()
        }
    }

    private func show() {
        let language = UserDefaults.standard.string(forKey: LocalMLXPreferenceKeys.interfaceLanguage) ?? "en"
        let locale = AppLanguage.locale(for: language)
        let view = QuickAskView(
            modelName: coordinator.modelLibrary.selectedModel?.name ?? coordinator.chatViewModel.loadedModelName,
            onSubmit: { [weak self] question in self?.submit(question) }
        )
        .environment(\.locale, locale)
        .environment(\.layoutDirection, locale.language.characterDirection == .rightToLeft ? .rightToLeft : .leftToRight)

        let panel = panel ?? QuickAskPanel()
        panel.onDismiss = { [weak self] in self?.close() }
        let hosting = NSHostingController(rootView: view)
        hosting.sizingOptions = .preferredContentSize
        panel.contentViewController = hosting
        self.panel = panel
        place(panel)
        panel.makeKeyAndOrderFront(nil)
    }

    /// In the upper third of the screen the pointer is on, where a launcher is expected.
    private func place(_ panel: NSPanel) {
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main else { return }
        panel.layoutIfNeeded()
        let frame = screen.visibleFrame
        panel.setFrameTopLeftPoint(NSPoint(
            x: frame.midX - panel.frame.width / 2,
            y: frame.maxY - frame.height * 0.22
        ))
    }

    private func close() {
        panel?.orderOut(nil)
        panel?.contentViewController = nil
    }

    private func submit(_ question: String) {
        close()
        MainWindowPresenter.show()
        Task { await coordinator.sendQuickPromptFromMenuBar(question) }
    }
}

/// Takes keyboard input without bringing the whole app forward.
private final class QuickAskPanel: NSPanel {
    var onDismiss: (() -> Void)?

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 92),
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isFloatingPanel = true
        level = .floating
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            standardWindowButton(button)?.isHidden = true
        }
    }

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        onDismiss?()
    }

    override func resignKey() {
        super.resignKey()
        onDismiss?()
    }
}

struct QuickAskView: View {
    let modelName: String?
    let onSubmit: (String) -> Void

    @State private var question = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "sparkles")
                    .foregroundStyle(LocalMLXTheme.accent)
                    .accessibilityHidden(true)
                TextField("Ask Local MLX anything", text: $question, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1...5)
                    .focused($isFocused)
                    .onSubmit(submit)
                    .accessibilityLabel("Question")
            }
            .font(.title3)

            HStack {
                if let modelName {
                    Text(verbatim: modelName)
                } else {
                    Text("No model selected")
                }
                Spacer()
                Text("Return to ask · Esc to close")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 560)
        .onAppear { isFocused = true }
    }

    private func submit() {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onSubmit(trimmed)
    }
}

#Preview("Quick Ask") {
    QuickAskView(modelName: "Qwen3 4B", onSubmit: { _ in })
}
#endif
