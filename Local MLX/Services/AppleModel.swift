import Foundation
import FoundationModels

/// The built-in Apple on-device model. It is never installed, imported or persisted in the library,
/// and it only uses `SystemLanguageModel` (no Private Cloud Compute).
extension LocalModel {
    static let appleIntelligenceID = UUID(uuidString: "A991E000-0000-4000-8000-000000000001")!

    static let appleIntelligence = LocalModel(
        id: appleIntelligenceID,
        name: "Apple Intelligence",
        directoryName: "",
        importedAt: .distantPast
    )

    var isAppleSystemModel: Bool { id == Self.appleIntelligenceID }
}

nonisolated enum AppleModelAvailability: Equatable, Sendable {
    case available
    case deviceNotEligible
    case intelligenceNotEnabled
    case modelNotReady
    case unavailable

    static var current: AppleModelAvailability {
        AppleModelAvailability(SystemLanguageModel.default.availability)
    }

    init(_ availability: SystemLanguageModel.Availability) {
        switch availability {
        case .available: self = .available
        case .unavailable(.deviceNotEligible): self = .deviceNotEligible
        case .unavailable(.appleIntelligenceNotEnabled): self = .intelligenceNotEnabled
        case .unavailable(.modelNotReady): self = .modelNotReady
        default: self = .unavailable
        }
    }

    /// Why the model can't be used, or `nil` when it is ready.
    var reason: String? {
        switch self {
        case .available: nil
        case .deviceNotEligible: String(localized: "This device doesn't support Apple Intelligence.")
        case .intelligenceNotEnabled: String(localized: "Turn on Apple Intelligence in Settings.")
        case .modelNotReady: String(localized: "The Apple model is still being prepared. Try again later.")
        case .unavailable: String(localized: "The Apple model is currently unavailable.")
        }
    }
}

nonisolated enum AppleModelError: LocalizedError, Equatable, Sendable {
    case unavailable(AppleModelAvailability)
    case unsupportedFeature
    case contextTooLong
    case blockedBySafety
    case unsupportedLanguage
    case busy

    var errorDescription: String? {
        switch self {
        case .unavailable(let availability):
            availability.reason ?? String(localized: "The Apple model is currently unavailable.")
        case .unsupportedFeature:
            String(localized: "This feature isn't available with the Apple model. Load a downloaded model to use it.")
        case .contextTooLong:
            String(localized: "This conversation is too long for the Apple model. Start a new chat or choose another model.")
        case .blockedBySafety:
            String(localized: "The Apple model declined this request for safety reasons.")
        case .unsupportedLanguage:
            String(localized: "The Apple model doesn't support this language.")
        case .busy:
            String(localized: "The Apple model is busy. Try again in a moment.")
        }
    }

    /// Replaces framework errors with readable ones. Other errors pass through unchanged.
    static func readable(_ error: any Error) -> any Error {
        guard let error = error as? LanguageModelError else { return error }
        switch error {
        case .contextSizeExceeded: return AppleModelError.contextTooLong
        case .guardrailViolation, .refusal: return AppleModelError.blockedBySafety
        case .unsupportedLanguageOrLocale: return AppleModelError.unsupportedLanguage
        case .rateLimited: return AppleModelError.busy
        default: return error
        }
    }
}

nonisolated struct AppleModelTurn: Equatable, Sendable {
    enum Role: Sendable {
        case user
        case assistant
    }

    let role: Role
    let text: String
}

/// The engine-owned context of an Apple model chat. A new session is built from it for every
/// response, so stop, edit and regenerate never depend on state left inside a previous session.
nonisolated struct AppleModelConversation: Equatable, Sendable {
    var instructions: String?
    var turns: [AppleModelTurn] = []

    init(instructions: String? = nil, turns: [AppleModelTurn] = []) {
        self.instructions = Self.normalized(instructions)
        self.turns = turns
    }

    init(history: [ChatMessage], instructions: String?) {
        self.init(
            instructions: instructions,
            turns: history.compactMap { message in
                let isUser = message.role == .user
                let text = isUser ? (message.modelPrompt ?? message.content) : message.content
                guard !text.isEmpty else { return nil }
                return AppleModelTurn(role: isUser ? .user : .assistant, text: text)
            }
        )
    }

    static func normalized(_ instructions: String?) -> String? {
        let trimmed = instructions?.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed?.isEmpty == false ? trimmed : nil
    }

    var transcript: Transcript {
        var entries: [Transcript.Entry] = []
        if let instructions {
            entries.append(.instructions(Transcript.Instructions(
                segments: [.text(Transcript.TextSegment(content: instructions))],
                toolDefinitions: []
            )))
        }
        for turn in turns {
            let segments: [Transcript.Segment] = [.text(Transcript.TextSegment(content: turn.text))]
            switch turn.role {
            case .user:
                entries.append(.prompt(Transcript.Prompt(segments: segments)))
            case .assistant:
                entries.append(.response(Transcript.Response(segments: segments)))
            }
        }
        return Transcript(entries: entries)
    }

    static func options(for settings: GenerationSettings) -> GenerationOptions {
        let sampling: GenerationOptions.SamplingMode = if settings.temperature <= 0 {
            .greedy
        } else if let topK = settings.topK, topK > 0 {
            .random(top: topK, seed: settings.seed)
        } else {
            .random(probabilityThreshold: settings.topP, seed: settings.seed)
        }
        return GenerationOptions(
            samplingMode: sampling,
            temperature: settings.temperature,
            maximumResponseTokens: settings.maxOutputTokens
        )
    }

    /// The framework streams cumulative snapshots; the chat expects only the new text.
    static func delta(from previous: String, to snapshot: String) -> String {
        guard snapshot.utf8.starts(with: previous.utf8) else { return "" }
        return String(decoding: snapshot.utf8.dropFirst(previous.utf8.count), as: UTF8.self)
    }
}
