import SwiftUI

/// Read-only reference of the app's keyboard shortcuts. Opened with ⌘/ or from the command palette.
struct KeyboardShortcutsView: View {
    @Environment(\.dismiss) private var dismiss

    private struct Entry: Identifiable {
        let title: LocalizedStringKey
        let keys: String
        var id: String { keys + "\(title)" }
    }

    private struct Group: Identifiable {
        let title: LocalizedStringKey
        let entries: [Entry]
        var id: String { "\(title)" }
    }

    private static var quickAskEntries: [Entry] {
        #if os(macOS)
        QuickAskShortcut.stored().symbols.map { [Entry(title: "Ask from any app", keys: $0)] } ?? []
        #else
        []
        #endif
    }

    private let groups: [Group] = [
        Group(title: "General", entries: [
            Entry(title: "New Conversation", keys: "⌘N"),
            Entry(title: "Command Palette", keys: "⌘K"),
            Entry(title: "Keyboard Shortcuts", keys: "⌘/"),
            Entry(title: "Toggle Inspector", keys: "⌥⌘I"),
        ] + KeyboardShortcutsView.quickAskEntries),
        Group(title: "Navigation", entries: [
            Entry(title: "Chat", keys: "⌘1"),
            Entry(title: "Models", keys: "⌘2"),
            Entry(title: "Discover", keys: "⌘3"),
            Entry(title: "Documents", keys: "⌘4"),
            Entry(title: "Skills", keys: "⌘5"),
            Entry(title: "History", keys: "⌘6"),
            Entry(title: "Compare", keys: "⌘7"),
            Entry(title: "Voice Studio", keys: "⌘8"),
        ]),
        Group(title: "Chat", entries: [
            Entry(title: "Focus Message Input", keys: "⌘L"),
            Entry(title: "Find in Conversation", keys: "⌘F"),
            Entry(title: "Send Message", keys: "⌘↩"),
            Entry(title: "Regenerate Response", keys: "⇧⌘R"),
            Entry(title: "Copy Last Response", keys: "⇧⌘C"),
            Entry(title: "Stop Generation", keys: "⌘."),
            Entry(title: "Toggle Thinking Mode", keys: "⇧⌘T"),
        ]),
        Group(title: "Models", entries: [
            Entry(title: "Run Benchmark", keys: "⇧⌘B"),
            Entry(title: "Manage Models", keys: "⇧⌘M"),
            Entry(title: "Unload Model", keys: "⇧⌘U"),
        ]),
    ]

    var body: some View {
        NavigationStack {
            List {
                ForEach(groups) { group in
                    Section(group.title) {
                        ForEach(group.entries) { entry in
                            HStack {
                                Text(entry.title)
                                Spacer()
                                Text(entry.keys)
                                    .font(.body.monospaced())
                                    .foregroundStyle(.secondary)
                                    .accessibilityLabel(Text(verbatim: entry.keys))
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            .localizedNavigationTitle("Keyboard Shortcuts")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 460)
        #endif
    }
}

#Preview {
    KeyboardShortcutsView()
}
