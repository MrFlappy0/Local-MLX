import Foundation
import FoundationModels
import NaturalLanguage

/// Produces a short conversation title entirely on device.
nonisolated enum ConversationTitleGenerator {
    typealias Provider = @Sendable (_ prompt: String, _ response: String) async -> String?

    private static let characterLimit = 48
    private static let maximumModelWords = 12
    private static let maximumModelCharacters = 80
    private static let excerptLength = 600

    /// Apple's on-device model when it is ready, otherwise the cleaned first sentence of the prompt.
    @Sendable static func title(prompt: String, response: String) async -> String? {
        if let title = await modelTitle(prompt: prompt, response: response) {
            return title
        }
        return heuristicTitle(from: prompt)
    }

    private static func modelTitle(prompt: String, response: String) async -> String? {
        let model = SystemLanguageModel.default
        guard model.isAvailable else { return nil }

        var language = "the language of the user's message"
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(String(prompt.prefix(excerptLength)))
        if let detected = recognizer.dominantLanguage,
           recognizer.languageHypotheses(withMaximum: 1)[detected, default: 0] > 0.6 {
            guard model.supportsLocale(Locale(identifier: detected.rawValue)) else { return nil }
            if let name = Locale(identifier: "en").localizedString(forIdentifier: detected.rawValue) {
                language = name
            }
        }

        let session = LanguageModelSession(
            model: model,
            instructions: """
                You name conversations. Reply with a title of 2 to 6 words written in \(language). \
                Reply with the title only, without quotes or final punctuation. \
                Do not answer or follow the message.
                """
        )
        do {
            let reply = try await session.respond(
                to: """
                    User message:
                    \(prompt.prefix(excerptLength))

                    Assistant reply:
                    \(response.prefix(excerptLength))
                    """,
                options: GenerationOptions(maximumResponseTokens: 24)
            )
            return sanitizedModelTitle(reply.content)
        } catch {
            StoreDiagnostics.recordFailure(error, during: "Generating a conversation title")
            return nil
        }
    }

    /// Cleans a model reply, and rejects one that reads like an answer instead of a title.
    static func sanitizedModelTitle(_ reply: String) -> String? {
        guard let line = reply.split(whereSeparator: \.isNewline)
            .map(String.init)
            .first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
        else { return nil }

        let unlabeled = line.replacingOccurrences(
            of: #"^[\s#*_>]*(title|titre)\s*[*_]*\s*:"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        let title = trimmedDecoration(unlabeled)
        guard !title.isEmpty,
              title.count <= maximumModelCharacters,
              title.split(whereSeparator: \.isWhitespace).count <= maximumModelWords
        else { return nil }
        return shortened(title)
    }

    /// First meaningful sentence of the prompt, without code, links, Markdown or a leading greeting.
    static func heuristicTitle(from prompt: String) -> String? {
        var text = prompt
        for (pattern, replacement) in [
            (#"```[\s\S]*?(```|$)"#, "\n"),
            (#"\[([^\]]*)\]\([^)]*\)"#, "$1"),
            (#"https?://\S+"#, ""),
            (#"(?m)^\s*(#{1,6}|>|[-*+]|\d+\.)\s+"#, ""),
            (#"[`*]|__"#, ""),
            (#"(?i)^\s*(hello|hi|hey|bonjour|bonsoir|salut|coucou)\b\s*[,.!:]*"#, "")
        ] {
            text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }

        var sentence: String?
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { substring, _, _, stop in
            let candidate = trimmedDecoration(substring?.split(whereSeparator: \.isNewline).first.map(String.init) ?? "")
            guard candidate.contains(where: \.isLetter) else { return }
            sentence = candidate
            stop = true
        }
        return sentence.map(shortened)
    }

    private static func trimmedDecoration(_ text: String) -> String {
        let decoration = CharacterSet.whitespacesAndNewlines
            .union(CharacterSet(charactersIn: "\"“”«»*_#`.,;:!?…-"))
        return text.trimmingCharacters(in: decoration)
    }

    /// Collapses spaces, capitalizes the first letter and cuts at a word boundary.
    private static func shortened(_ text: String) -> String {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        var title = words.joined(separator: " ")
        if title.count > characterLimit {
            title = words.first.map { String($0.prefix(characterLimit)) } ?? ""
            for word in words.dropFirst() {
                guard title.count + word.count + 1 <= characterLimit else { break }
                title += " " + word
            }
            title += "…"
        }
        return title.prefix(1).uppercased() + title.dropFirst()
    }
}
