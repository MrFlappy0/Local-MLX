import Foundation

/// Asked of the model when its reply will be heard rather than read.
nonisolated enum SpokenReplyStyle {
    static let instruction = """
        Your reply will be read aloud in a voice conversation. Answer in the language of the question, \
        in short natural sentences, without lists, tables, headings, code, links or emoji. \
        Keep it under 80 words unless more detail is asked for.
        """
}

/// How long a silence ends the person's turn.
nonisolated enum ReplyPause: String, CaseIterable, Identifiable, Sendable {
    case short, normal, long

    static let preferenceKey = "localMLX.replyPause"

    var id: String { rawValue }

    var seconds: Double {
        switch self {
        case .short: 0.9
        case .normal: 1.4
        case .long: 2.4
        }
    }

    static var current: ReplyPause {
        UserDefaults.standard.string(forKey: preferenceKey).flatMap(ReplyPause.init) ?? .normal
    }
}
