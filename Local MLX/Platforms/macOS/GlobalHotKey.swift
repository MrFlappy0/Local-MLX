#if os(macOS)
import Carbon.HIToolbox

/// The key combinations offered for asking a question from any app.
nonisolated enum QuickAskShortcut: String, CaseIterable, Identifiable, Sendable {
    case optionShiftSpace
    case controlOptionCommandSpace
    case off

    static let preferenceKey = "localMLX.quickAskShortcut"

    static func stored(in defaults: UserDefaults = .standard) -> QuickAskShortcut {
        defaults.string(forKey: preferenceKey).flatMap(QuickAskShortcut.init) ?? .optionShiftSpace
    }

    var id: String { rawValue }

    /// Shown as is: key symbols read the same in every language.
    var symbols: String? {
        switch self {
        case .optionShiftSpace: "⌥⇧Space"
        case .controlOptionCommandSpace: "⌃⌥⌘Space"
        case .off: nil
        }
    }

    var carbonKeys: (code: UInt32, modifiers: UInt32)? {
        switch self {
        case .optionShiftSpace:
            (UInt32(kVK_Space), UInt32(optionKey | shiftKey))
        case .controlOptionCommandSpace:
            (UInt32(kVK_Space), UInt32(controlKey | optionKey | cmdKey))
        case .off:
            nil
        }
    }
}

/// One system-wide key combination. Carbon's hot keys work in the sandbox and need no
/// accessibility permission, because the system only reports this combination.
@MainActor
final class GlobalHotKey {
    private var reference: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
    }

    /// Returns false when the system refused the combination.
    @discardableResult
    func register(_ shortcut: QuickAskShortcut) -> Bool {
        if let reference {
            UnregisterEventHotKey(reference)
            self.reference = nil
        }
        guard let keys = shortcut.carbonKeys else { return true }
        installHandlerIfNeeded()
        let identifier = EventHotKeyID(signature: 0x4C4D_4C58, id: 1) // "LMLX"
        return RegisterEventHotKey(
            keys.code, keys.modifiers, identifier, GetApplicationEventTarget(), 0, &reference
        ) == noErr
    }

    /// The object lives as long as the app, so the unretained pointer stays valid.
    private func installHandlerIfNeeded() {
        guard handler == nil else { return }
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, context in
                guard let context else { return OSStatus(eventNotHandledErr) }
                nonisolated(unsafe) let pointer = context
                // Carbon delivers application events on the main thread.
                MainActor.assumeIsolated {
                    Unmanaged<GlobalHotKey>.fromOpaque(pointer).takeUnretainedValue().action()
                }
                return noErr
            },
            1,
            &event,
            Unmanaged.passUnretained(self).toOpaque(),
            &handler
        )
    }
}
#endif
