import Foundation
import OSLog

/// A conversation written as Markdown.
extension LocalConversationStore {
    static func markdown(for conversation: LocalConversation) -> String {
        var lines = [
            "# \(conversation.title)",
            "",
            "- \(localizedString("Created: \(conversation.createdAt.formatted(date: .long, time: .shortened))"))",
        ]
        if let modelName = conversation.modelName, !modelName.isEmpty {
            lines.append("- \(localizedString("Model: \(modelName)"))")
        }
        lines.append("")

        for message in conversation.messages {
            let speaker = message.role == .user ? localizedString("You") : (conversation.modelName ?? "Local MLX")
            lines.append("## \(speaker)")
            lines.append("")
            lines.append(message.content)
            lines.append("")

            if let attachments = message.attachments, !attachments.isEmpty {
                lines.append(localizedString("Attachments:"))
                for attachment in attachments {
                    let truncationNote = attachment.isTruncated
                        ? localizedString(" (extracted excerpt was truncated)")
                        : ""
                    lines.append("- \(attachment.fileName)\(truncationNote)")
                }
                lines.append("")
            }

            if message.role == .assistant, let metrics = message.generationMetrics {
                let speed = metrics.tokensPerSecond.map {
                    $0.formatted(.number.precision(.fractionLength(1))) + " tok/s"
                }
                if let speed {
                    let localizedSpeed = localizedString("Generation speed: \(speed)")
                    let sourceNote = metrics.usesEstimatedTokenCount
                        ? " (\(localizedString("estimated")))"
                        : ""
                    lines.append("_\(localizedSpeed)\(sourceNote)_")
                    lines.append("")
                }
            }
        }

        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }
}
