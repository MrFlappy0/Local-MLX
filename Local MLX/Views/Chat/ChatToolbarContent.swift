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
    /// iPhone keeps only the inspector: new chats live in the drawer and stop lives in the composer.
    var isCompact = false
    /// Both are needed to follow a model download from the chat.
    var modelCenter: ModelCenterViewModel?
    var library: LocalModelLibrary?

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

            ToolbarItem(placement: .primaryAction) {
                if isResettingConversation {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Starting a New Conversation")
                } else if isStoppingGeneration {
                    ProgressView("Stopping Generation")
                        .controlSize(.small)
                } else if isGenerating {
                    Button(action: onStop) {
                        Label("Stop Generation", systemImage: "stop.fill")
                    }
                    .help("Stop the current response")
                    .accessibilityHint("Stop the current response")
                } else if isServingExternalRequest {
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
