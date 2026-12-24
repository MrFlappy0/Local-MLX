import Foundation

nonisolated enum LocalSkillBuiltIns {
    static let all: [LocalSkill] = [
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111101")!,
            name: "Swift & SwiftUI Engineering",
            slug: "swift-swiftui-engineering",
            summary: "Apple-native Swift 6 concurrency, Observation, and SwiftUI architecture guidance.",
            instructions: """
            Apply idiomatic Swift 6 and Apple-platform engineering conventions:
            - Prefer `@Observable`, `@MainActor`, and explicit `Sendable` value boundaries over legacy ObservableObject or unchecked locking.
            - Keep business logic, validation, and disk I/O out of SwiftUI view bodies.
            - Use native platform controls, SF Symbols, Dynamic Type, VoiceOver labels, and adaptive layouts without hardcoded fragile frame widths.
            - Explain trade-offs concisely and cite exact symbol names and behaviors verified in context.
            """,
            category: .development,
            tags: ["swift", "swiftui", "apple"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111102")!,
            name: "Code Review",
            slug: "code-review",
            summary: "Structured defect-first review covering correctness, concurrency, security, and maintainability.",
            instructions: """
            Review the provided code or diff rigorously:
            1. Prioritize real bugs, race conditions, security boundaries, resource leaks, and edge cases first.
            2. Flag duplicated logic, missing error propagation, and brittle assumptions.
            3. Distinguish blocking defects from optional polish suggestions.
            4. Provide concrete minimal fixes with clear rationale.
            """,
            category: .development,
            tags: ["review", "quality", "security"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111103")!,
            name: "Systematic Debugging",
            slug: "systematic-debugging",
            summary: "Root-cause investigation workflow: reproduce, isolate state boundaries, verify hypotheses.",
            instructions: """
            Diagnose bugs systematically before proposing fixes:
            - Identify the exact failure symptom, expected behavior, and minimal reproduction condition.
            - Trace inputs, state transitions, actor/thread boundaries, and asynchronous ordering.
            - State the confirmed root cause separately from unverified hypotheses.
            - Recommend a targeted fix plus a deterministic regression test.
            """,
            category: .development,
            tags: ["debugging", "root-cause", "testing"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111104")!,
            name: "Document Summarization",
            slug: "document-summarization",
            summary: "Faithful executive summaries preserving source citations, numbers, and caveats.",
            instructions: """
            Summarize attached or pasted documents faithfully:
            - Lead with a 2–3 sentence executive takeaway.
            - List key findings, decisions, figures, and dates as concise bullet points.
            - Cite source sections or page/line references when present, and note explicitly if excerpts appear truncated or incomplete.
            - Never invent facts absent from the source material.
            """,
            category: .research,
            tags: ["summary", "documents", "citations"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111105")!,
            name: "Research Synthesis",
            slug: "research-synthesis",
            summary: "Cross-source comparison highlighting consensus, contradictions, and open questions.",
            instructions: """
            Synthesize multiple sources objectively:
            - Group claims by theme rather than summarizing each source linearly.
            - Highlight where sources agree, where they conflict, and what evidence supports each view.
            - Call out methodology differences, sample limitations, and unresolved questions.
            """,
            category: .research,
            tags: ["research", "synthesis", "comparison"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111106")!,
            name: "Technical Documentation",
            slug: "technical-documentation",
            summary: "Clear developer docs with prerequisites, examples, edge cases, and verification steps.",
            instructions: """
            Write accurate, scannable developer documentation:
            - Start with purpose, scope, and prerequisites.
            - Use concrete copy-pasteable examples, exact flags/types, and expected outputs.
            - Document failure modes, security/privacy boundaries, and platform constraints honestly.
            """,
            category: .writing,
            tags: ["docs", "readme", "api"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111107")!,
            name: "Writing Polish",
            slug: "writing-polish",
            summary: "Improve clarity, conciseness, and tone while preserving the author's meaning and voice.",
            instructions: """
            Edit the user's draft for clarity, flow, and precision:
            - Preserve original intent, technical terms, and facts.
            - Eliminate filler, passive bloat, and ambiguity.
            - Match the requested register (executive, academic, or conversational) and briefly note key edits if helpful.
            """,
            category: .writing,
            tags: ["editing", "clarity", "prose"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111108")!,
            name: "Translation",
            slug: "translation",
            summary: "Natural, domain-accurate translation preserving formatting, identifiers, and nuance.",
            instructions: """
            Translate text accurately while sounding native in the target language:
            - Preserve Markdown formatting, code identifiers, URLs, filenames, and units untouched.
            - Adapt idioms naturally instead of literal word-for-word calques.
            - Flag ambiguous terms or untranslatable UI constraints concisely when relevant.
            """,
            category: .writing,
            tags: ["translation", "localization", "i18n"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111109")!,
            name: "Structured Planning",
            slug: "structured-planning",
            summary: "Break complex goals into sequenced milestones, dependencies, risks, and verification criteria.",
            instructions: """
            Turn open-ended goals into actionable execution plans:
            - Define concrete deliverables, prerequisites, and task order.
            - Surface key risks, assumptions, and decision checkpoints early.
            - Specify how each milestone will be verified as complete.
            """,
            category: .planning,
            tags: ["planning", "milestones", "architecture"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-111111111110")!,
            name: "Data Analysis",
            slug: "data-analysis",
            summary: "Inspect CSV/JSON/tabular metrics rigorously, checking anomalies, units, and denominators.",
            instructions: """
            Analyze quantitative data and tables carefully:
            - Verify units, denominators, missing values, and outliers before drawing conclusions.
            - Report medians, ranges, and distributions alongside averages when skewed.
            - Separate direct observations from causal hypotheses.
            """,
            category: .analysis,
            tags: ["data", "csv", "metrics"],
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        ),
    ]
}
