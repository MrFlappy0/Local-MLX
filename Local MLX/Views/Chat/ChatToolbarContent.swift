import SwiftUI

/// Pure rules behind the chat toolbar, kept free of view state so they can be tested.
enum ChatToolbarRules {
    /// A new conversation can start only when the current one has content and no work is running.
    static func canStartNewConversation(messageCount: Int, isBusy: Bool) -> Bool {
        messageCount > 0 && !isBusy
    }
}

/// Primary toolbar of the chat screen: workspaces, stop or new conversation, and inspector.
struct ChatToolbarContent: ToolbarContent {
    let isResettingConversation: Bool
    let isStoppingGeneration: Bool
    let isGenerating: Bool
    let isServingExternalRequest: Bool
    let canStartNewConversation: Bool
    let onShowWorkspaces: () -> Void
    let onStop: () -> Void
    let onNewConversation: () -> Void
    let onToggleInspector: () -> Void
    /// iPhone keeps new chat and the inspector: stop lives in the composer.
    var isCompact = false
    /// Both are needed to follow a model download from the chat.
    var modelCenter: ModelCenterViewModel?
    var library: LocalModelLibrary?
    var isPrivateChat = false
    var canTogglePrivateChat = false
    var onTogglePrivateChat: () -> Void = {}
    /// Absent while there is nothing to search. The Mac uses the menu bar instead.
    var onFind: (() -> Void)?

    /// iPhone has room for one of the two: private chat while the chat is empty, new chat once it isn't.
    private var showsPrivateChatButton: Bool {
        !isCompact || isPrivateChat || !canStartNewConversation
    }

    var body: some ToolbarContent {
        if let modelCenter, let library,
           ModelDownloadToolbarButton.isNeeded(modelCenter: modelCenter, library: library) {
            ToolbarItem(placement: .automatic) {
                ModelDownloadToolbarButton(
                    modelCenter: modelCenter,
                    library: library,
                    isModelBusy: isGenerating || isStoppingGeneration || isServingExternalRequest
                        || isResettingConversation
                )
            }
        }

        if !isCompact {
            ToolbarItem(placement: .automatic) {
                Button(action: onShowWorkspaces) {
                    Label("Document Workspaces", systemImage: "folder")
                }
                .help("Search local document collections")
                .accessibilityHint("Search local document collections")
            }
        }

        if showsPrivateChatButton {
            ToolbarItem(placement: .automatic) {
                Button(action: onTogglePrivateChat) {
                    Label(
                        isPrivateChat ? "Leave Private Chat" : "New Private Chat",
                        systemImage: isPrivateChat ? "eye.slash.fill" : "eye.slash"
                    )
                }
                .tint(isPrivateChat ? LocalMLXTheme.accent : .primary)
                .disabled(!canTogglePrivateChat)
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .help(isPrivateChat
                    ? "Leave and erase the private chat"
                    : "Start a chat that is not saved, synced or remembered")
            }
        }

        // Workspace tools, the conversation action and the inspector read as separate groups.
        if !isCompact {
            ToolbarSpacer(.fixed)
        }

        if !isCompact || !showsPrivateChatButton {
            ToolbarItem(placement: .primaryAction) {
                if isResettingConversation {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Starting a New Conversation")
                } else if !isCompact, isStoppingGeneration {
                    ProgressView("Stopping Generation")
                        .controlSize(.small)
                } else if !isCompact, isGenerating {
                    Button(action: onStop) {
                        Label("Stop Generation", systemImage: "stop.fill")
                    }
                    .help("Stop the current response")
                    .accessibilityHint("Stop the current response")
                } else if !isCompact, isServingExternalRequest {
                    LocalMLXStatusPill(title: "Serving Local API", symbol: "network")
                } else {
                    Button(action: onNewConversation) {
                        Label("New Conversation", systemImage: "square.and.pencil")
                    }
                    .disabled(!canStartNewConversation)
                    .help("Start a new conversation")
                    .accessibilityHint("Start a new conversation")
                }
            }
        }

        #if os(iOS)
        if let onFind {
            ToolbarItem(placement: .secondaryAction) {
                Button(action: onFind) {
                    Label("Find in Conversation", systemImage: "magnifyingglass")
                }
                .keyboardShortcut("f", modifiers: .command)
            }
        }
        #endif

        if !isCompact {
            ToolbarSpacer(.fixed)
        }

        ToolbarItem(placement: .automatic) {
            Button(action: onToggleInspector) {
                Label("Inspector", systemImage: "sidebar.right")
            }
            .tint(.primary)
            .help("Show or hide model and sampling inspector")
            .accessibilityHint("Show or hide model and sampling inspector")
        }
    }
}
