import Foundation

nonisolated enum ChatPromptCategory: String, CaseIterable, Identifiable, Sendable {
    case documents
    case coding
    case writing
    case planning

    var id: String { rawValue }

    var title: String {
        switch self {
        case .documents: String(localized: "Documents and research")
        case .coding: String(localized: "Code")
        case .writing: String(localized: "Writing")
        case .planning: String(localized: "Planning")
        }
    }
}

nonisolated enum ChatPromptTemplate: String, CaseIterable, Identifiable, Sendable {
    case summarize
    case extractKeyPoints
    case explainCode
    case reviewCode
    case designTests
    case improveWriting
    case proofread
    case makePlan

    var id: String { rawValue }

    var category: ChatPromptCategory {
        switch self {
        case .summarize, .extractKeyPoints: .documents
        case .explainCode, .reviewCode, .designTests: .coding
        case .improveWriting, .proofread: .writing
        case .makePlan: .planning
        }
    }

    var symbol: String {
        switch self {
        case .summarize: "text.alignleft"
        case .extractKeyPoints: "list.bullet.rectangle"
        case .explainCode: "chevron.left.forwardslash.chevron.right"
        case .reviewCode: "ladybug"
        case .designTests: "checkmark.shield"
        case .improveWriting: "pencil.line"
        case .proofread: "textformat.abc"
        case .makePlan: "list.number"
        }
    }

    var title: String {
        switch self {
        case .summarize: String(localized: "Summarize")
        case .extractKeyPoints: String(localized: "Extract key points")
        case .explainCode: String(localized: "Explain code")
        case .reviewCode: String(localized: "Review for bugs")
        case .designTests: String(localized: "Design tests")
        case .improveWriting: String(localized: "Improve writing")
        case .proofread: String(localized: "Proofread")
        case .makePlan: String(localized: "Make a plan")
        }
    }

    var subtitle: String {
        switch self {
        case .summarize: String(localized: "Get a short summary of a text")
        case .extractKeyPoints: String(localized: "Find decisions and action items")
        case .explainCode: String(localized: "Understand a snippet step by step")
        case .reviewCode: String(localized: "Find issues and minimal fixes")
        case .designTests: String(localized: "Cover common and edge cases")
        case .improveWriting: String(localized: "Make a draft clearer and smoother")
        case .proofread: String(localized: "Correct language without rewriting")
        case .makePlan: String(localized: "Turn a goal into practical steps")
        }
    }

    var prompt: String {
        switch self {
        case .summarize:
            String(localized: "Summarize the text below in five concise bullet points. Preserve the main ideas and flag any uncertainty:\n\n")
        case .extractKeyPoints:
            String(localized: "Read the text below and return its key points, decisions, open questions, and action items. Do not invent missing details:\n\n")
        case .explainCode:
            String(localized: "Explain this code for a developer. Start with what it does, then walk through the important steps, edge cases, and assumptions:\n\n")
        case .reviewCode:
            String(localized: "Review this code for likely bugs. For each issue, identify the relevant code, explain the impact, and suggest a minimal fix. If no issue is evident, say so:\n\n")
        case .designTests:
            String(localized: "Propose focused tests for this code or behavior. Group them into normal cases, edge cases, and failure cases. Do not rewrite the source code:\n\n")
        case .improveWriting:
            String(localized: "Revise the text below for clarity and flow while preserving its meaning, tone, and key details. Return the revised text, then brief notes:\n\n")
        case .proofread:
            String(localized: "Correct spelling, grammar, and punctuation in the text below. Preserve the wording wherever possible and return only the corrected text:\n\n")
        case .makePlan:
            String(localized: "Turn this goal into a practical plan. List the steps in order, identify prerequisites, and point out any important unknowns:\n\n")
        }
    }
}

nonisolated enum ConversationInstructionPreset: String, CaseIterable, Identifiable, Sendable {
    case concise
    case coding
    case tutor

    var id: String { rawValue }

    var title: String {
        switch self {
        case .concise: String(localized: "Concise Answers")
        case .coding: String(localized: "Swift Coding Assistant")
        case .tutor: String(localized: "Study Tutor")
        }
    }

    var instructions: String {
        switch self {
        case .concise:
            String(localized: "Answer clearly and directly. Keep answers concise, and use headings or lists only when they improve readability.")
        case .coding:
            String(localized: "Act as a careful Swift coding assistant. Explain important trade-offs and provide complete, compilable examples when useful. Preserve existing behavior unless asked to change it.")
        case .tutor:
            String(localized: "Teach step by step using simple examples. Check understanding with short questions when useful, and adapt explanations to the learner's level.")
        }
    }
}
