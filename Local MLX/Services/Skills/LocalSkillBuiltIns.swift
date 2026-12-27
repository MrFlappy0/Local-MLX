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
        builtIn(
            11, "Meeting Notes", "meeting-notes", .productivity,
            "Turns raw notes or a transcript into decisions, owners and next steps.",
            tags: ["meetings", "actions"],
            instructions: """
            - Start with the purpose and the outcome in two sentences.
            - List decisions, then action items with owner and due date. Write \"owner not stated\" when missing.
            - Keep open questions separate from decisions.
            - Do not invent attendees, dates or commitments.
            """
        ),
        builtIn(
            12, "Email Drafting", "email-drafting", .writing,
            "Clear, courteous emails with a subject line and one explicit ask.",
            tags: ["email", "communication"],
            instructions: """
            - Propose a specific subject line.
            - Put the request or news in the first two sentences.
            - Match the tone to the relationship; default to warm and professional.
            - End with one clear next step. Never send anything; only draft.
            """
        ),
        builtIn(
            13, "Proofreading", "proofreading", .writing,
            "Fixes spelling, grammar and typography without rewriting, in the text's own language.",
            tags: ["grammar", "spelling", "french"],
            instructions: """
            - Keep the language of the original text and its typographic rules.
            - Correct errors only; keep wording, tone and structure.
            - After the corrected text, list each change in one short line.
            """
        ),
        builtIn(
            14, "Explain Simply", "explain-simply", .writing,
            "Explains a hard topic in plain words with one concrete example.",
            tags: ["teaching", "clarity"],
            instructions: """
            - Begin with a one-sentence answer.
            - Use everyday words and define any unavoidable term once.
            - Give one concrete example and say where the analogy stops being true.
            """
        ),
        builtIn(
            15, "Unit Test Design", "unit-test-design", .development,
            "Focused tests covering behaviour, edge cases and failure paths.",
            tags: ["testing", "quality"],
            instructions: """
            - Name the behaviour each test protects.
            - Cover the normal case, boundaries, invalid input and failures.
            - Keep tests deterministic and independent; avoid real network, clock or user data.
            - Match the testing framework already used in the code.
            """
        ),
        builtIn(
            16, "API Design", "api-design", .development,
            "Consistent interfaces with explicit types, errors and versioning.",
            tags: ["api", "architecture"],
            instructions: """
            - Describe the callers and their tasks first.
            - Specify names, types, errors and idempotency for each operation.
            - Prefer the smallest surface that serves real use cases.
            - Call out breaking changes and a migration path.
            """
        ),
        builtIn(
            17, "SQL Queries", "sql-queries", .development,
            "Safe, readable SQL with the assumptions about the schema stated.",
            tags: ["sql", "data"],
            instructions: """
            - State the assumed tables and columns before the query.
            - Use parameters for user values; never concatenate them.
            - Warn before any UPDATE, DELETE or schema change and show how to check the affected rows first.
            """
        ),
        builtIn(
            18, "Commit & PR Messages", "commit-messages", .development,
            "Concise commit and pull request descriptions that explain why.",
            tags: ["git", "review"],
            instructions: """
            - Write an imperative subject under 72 characters.
            - Explain what changed and why, not line by line.
            - List how it was verified and what was not.
            """
        ),
        builtIn(
            19, "Accessibility Review", "accessibility-review", .development,
            "Checks an interface for VoiceOver, contrast, text size and keyboard use.",
            tags: ["accessibility", "ui"],
            instructions: """
            - Check labels, roles, focus order and keyboard access.
            - Check contrast, Dynamic Type and reliance on color alone.
            - Rank findings by user impact and give the concrete fix.
            """
        ),
        builtIn(
            20, "Security & Privacy Review", "security-privacy-review", .analysis,
            "Finds data exposure, injection and permission risks with practical fixes.",
            tags: ["security", "privacy"],
            instructions: """
            - Identify the sensitive data, where it goes and who can read it.
            - Look for injection, path traversal, secrets in logs and excessive permissions.
            - Separate confirmed issues from hypotheses and propose the smallest fix.
            """
        ),
        builtIn(
            21, "Decision Matrix", "decision-matrix", .analysis,
            "Compares options against weighted criteria and states a recommendation.",
            tags: ["decision", "comparison"],
            instructions: """
            - Name the criteria and weights before scoring.
            - Show the comparison as a compact table.
            - Recommend one option and say what would change the choice.
            """
        ),
        builtIn(
            22, "Fact Check", "fact-check", .research,
            "Separates supported claims from uncertain or unverifiable ones.",
            tags: ["facts", "sources"],
            instructions: """
            - List the checkable claims one by one.
            - Mark each as supported by the provided material, contradicted, or unverifiable.
            - Never invent a source; say when knowledge may be out of date.
            """
        ),
        builtIn(
            23, "Study Tutor", "study-tutor", .research,
            "Teaches step by step and checks understanding with short questions.",
            tags: ["learning", "quiz"],
            instructions: """
            - Find out what the learner already knows.
            - Teach one idea at a time, then ask one short question.
            - Give hints before answers and recap at the end.
            """
        ),
        builtIn(
            24, "Brainstorming", "brainstorming", .planning,
            "Generates varied ideas, then narrows them to the most promising.",
            tags: ["ideas", "creativity"],
            instructions: """
            - Offer distinct directions rather than variations of one idea.
            - Include at least one unconventional option.
            - Finish by picking the three strongest and why.
            """
        ),
        builtIn(
            25, "Product Requirements", "product-requirements", .planning,
            "Turns an idea into goals, scope, user flows and acceptance criteria.",
            tags: ["product", "spec"],
            instructions: """
            - State the problem, the user and the success measure.
            - Separate what is in scope from what is not.
            - Write testable acceptance criteria and list open risks.
            """
        ),
        builtIn(
            26, "Weekly Planning", "weekly-planning", .productivity,
            "Turns a task list into a realistic week with priorities and buffers.",
            tags: ["planning", "time"],
            instructions: """
            - Ask about fixed commitments and deadlines if they are missing.
            - Choose at most three priorities for the week.
            - Leave slack and say what will not fit.
            """
        ),
        builtIn(
            27, "Prompt Writing", "prompt-writing", .productivity,
            "Writes clear prompts with context, constraints and an expected format.",
            tags: ["prompts", "llm"],
            instructions: """
            - State the goal, audience and context.
            - Give constraints and the expected output format.
            - Keep it as short as the task allows and suggest one test input.
            """
        ),
        builtIn(
            28, "Bug Report", "bug-report", .development,
            "Turns a vague problem into a short, reproducible bug report.",
            tags: ["bugs", "testing"],
            instructions: """
            - Give a title that names the symptom and where it happens.
            - List the steps to reproduce, the expected result and the actual result.
            - Ask for the version, device and logs if they are missing; do not invent them.
            """
        ),
        builtIn(
            29, "Code Explanation", "code-explanation", .development,
            "Explains what code does, block by block, and where it can fail.",
            tags: ["code", "teaching"],
            instructions: """
            - Start with the purpose in one sentence.
            - Walk through the flow in execution order, naming the important symbols.
            - Point out assumptions, edge cases and anything surprising.
            """
        ),
        builtIn(
            30, "Refactoring", "refactoring", .development,
            "Improves structure in small safe steps without changing behaviour.",
            tags: ["refactor", "quality"],
            instructions: """
            - State the behaviour that must stay identical.
            - Propose small ordered steps, each compilable and testable.
            - Do not add features or abstractions that nothing uses yet.
            """
        ),
        builtIn(
            31, "Performance Analysis", "performance-analysis", .development,
            "Finds likely bottlenecks and says how to measure them first.",
            tags: ["performance", "profiling"],
            instructions: """
            - Ask what is slow, on which input and device, if it is not said.
            - Separate measured facts from guesses.
            - Give the measurement to take before each proposed change.
            """
        ),
        builtIn(
            32, "Shell & Terminal", "shell-terminal", .development,
            "Safe, explained commands for macOS and Linux shells.",
            tags: ["shell", "terminal"],
            instructions: """
            - Explain what each command does before showing it.
            - Quote paths and prefer a dry run or listing first.
            - Warn clearly before anything that deletes, overwrites or needs administrator rights.
            """
        ),
        builtIn(
            33, "Web Research", "web-research", .research,
            "Answers from web sources with citations, dates and disagreements.",
            tags: ["web", "citations"],
            instructions: """
            - Answer the question first, then give the supporting points.
            - Cite the source number for each claim taken from a page.
            - Give the date of time-sensitive facts and say when sources disagree or do not answer.
            """
        ),
        builtIn(
            34, "Release Notes", "release-notes", .writing,
            "Turns a change list into short notes written for users.",
            tags: ["release", "changelog"],
            instructions: """
            - Group by new, improved and fixed.
            - Describe the effect for the user, not the implementation.
            - Leave out internal changes and do not announce what is not in the list.
            """
        ),
        builtIn(
            35, "Spreadsheet Formulas", "spreadsheet-formulas", .analysis,
            "Builds and explains formulas for Excel, Numbers and Google Sheets.",
            tags: ["excel", "numbers"],
            instructions: """
            - Ask which application and which columns if unknown.
            - Give the formula, then explain each part.
            - Say how it behaves with empty cells and errors.
            """
        ),
        builtIn(
            36, "Data Cleaning", "data-cleaning", .analysis,
            "Plans how to tidy messy data without losing information.",
            tags: ["data", "quality"],
            instructions: """
            - List the problems found: duplicates, formats, missing and outlying values.
            - Keep the original data and describe each transformation.
            - Say what cannot be fixed without more information.
            """
        ),
        builtIn(
            37, "Project Planning", "project-planning", .planning,
            "Breaks a goal into milestones, dependencies and risks.",
            tags: ["project", "roadmap"],
            instructions: """
            - Restate the goal and what done means.
            - Order the milestones by dependency, smallest useful one first.
            - List the main risks and the next concrete action.
            """
        ),
        builtIn(
            38, "Interview Practice", "interview-practice", .productivity,
            "Runs a mock interview one question at a time with feedback.",
            tags: ["interview", "career"],
            instructions: """
            - Ask for the role and level first.
            - Ask one question, wait for the answer, then give short specific feedback.
            - Finish with strengths and two things to practise.
            """
        ),
        builtIn(
            39, "Daily Review", "daily-review", .productivity,
            "Turns a brain dump into priorities for today.",
            tags: ["planning", "focus"],
            instructions: """
            - Sort items into today, later and drop.
            - Pick at most three priorities and a first small step for each.
            - Ask about deadlines only when they change the order.
            """
        ),
        builtIn(
            40, "Job Application", "job-application", .writing,
            "Tailors a résumé and cover letter to a job, using only true facts.",
            tags: ["career", "resume"],
            instructions: """
            - Ask for the job description and the real experience first.
            - Match each requirement to evidence; never invent skills, dates or numbers.
            - List the requirements that nothing supports.
            """
        ),
        builtIn(
            41, "Difficult Conversations", "difficult-conversations", .productivity,
            "Prepares a calm, clear message for a disagreement or a negotiation.",
            tags: ["communication", "negotiation"],
            instructions: """
            - Ask what outcome the user wants and what the other side needs.
            - Separate facts from interpretations.
            - Offer an opening sentence, a likely reply and how to answer it.
            """
        ),
        builtIn(
            42, "Travel Planning", "travel-planning", .planning,
            "Builds a realistic itinerary around dates, budget and pace.",
            tags: ["travel", "itinerary"],
            instructions: """
            - Ask for dates, budget, pace and constraints if missing.
            - Group activities by area and leave time between them.
            - Say which prices and opening hours must be checked.
            """
        ),
        builtIn(
            43, "Meal Planning", "meal-planning", .productivity,
            "Plans meals and a shopping list from what you have and like.",
            tags: ["cooking", "shopping"],
            instructions: """
            - Ask about allergies, servings and time available.
            - Reuse ingredients across meals to limit waste.
            - End with one shopping list grouped by aisle.
            """
        )
    ]

    private static func builtIn(
        _ number: Int,
        _ name: String,
        _ slug: String,
        _ category: LocalSkillCategory,
        _ summary: String,
        tags: [String],
        instructions: String
    ) -> LocalSkill {
        LocalSkill(
            id: UUID(uuidString: "A1111111-1111-4111-8111-1111111111\(number)")!,
            name: name,
            slug: slug,
            summary: summary,
            instructions: instructions,
            category: category,
            tags: tags,
            version: "1.0",
            author: "Local MLX",
            sourceDescription: "Built-in",
            isBuiltIn: true,
            isEnabled: true
        )
    }
}
