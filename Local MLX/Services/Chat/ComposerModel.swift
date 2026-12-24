import Foundation
import Observation

/// What is being written in the chat composer. It outlives the chat screen, so changing
/// section never loses a draft.
@MainActor
@Observable
final class ComposerModel {
    var text = ""
    var attachments: [DocumentAttachment] = []
    var isExtractingAttachments = false
    var editingMessageID: UUID?
    /// What was in the composer before editing started.
    var textBeforeEditing: (text: String, attachments: [DocumentAttachment])?

    @ObservationIgnored var imageImportTask: Task<Void, Never>?
    @ObservationIgnored var imageImportID: UUID?
    /// The chat the pending edit belongs to.
    @ObservationIgnored var conversationID: UUID?

    /// Adds text coming from outside the composer without replacing what is already there.
    static func appending(_ addition: String, to text: String) -> String {
        guard !text.isEmpty else { return addition }
        guard !addition.isEmpty else { return text }
        return text + "\n\n" + addition
    }
}
