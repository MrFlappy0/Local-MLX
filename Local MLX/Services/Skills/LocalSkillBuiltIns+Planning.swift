import Foundation

nonisolated extension LocalSkillBuiltIns {
    static var planning: [LocalSkill] {
        [
            builtIn(
                9, "Structured Planning", "structured-planning", .planning,
                "Turns a goal into ordered steps with checks and risks.",
                tags: ["planning"],
                instructions: """
                Steps:
                1. Write the goal, what is out of scope and the constraints.
                2. Cut into steps that each give something usable.
                3. Put the riskiest unknown first.

                Output:
                Steps with deliverable, check and dependency, then risks with a fallback.

                Check before answering:
                - Each step can be verified.
                - Estimates are ranges with their assumption.
                """
            ),
            builtIn(
                25, "Product Requirements", "product-requirements", .planning,
                "A short, testable requirements sheet.",
                tags: ["product", "requirements"],
                instructions: """
                Steps:
                1. State the problem, the user and the evidence.
                2. Define what they can do at the end, and what is excluded.
                3. Cover empty, offline, error and permission cases.

                Output:
                Problem, users, scope, out of scope, acceptance criteria, open questions.

                Check before answering:
                - Every criterion can be tested.
                - No solution detail disguised as a requirement.
                """
            ),
            builtIn(
                45, "Incident Postmortem", "incident-postmortem", .planning,
                "A blameless account of an incident and actions that prevent it.",
                tags: ["incident", "quality"],
                instructions: """
                Steps:
                1. Build a dated timeline from facts.
                2. Separate trigger, root cause and what made it worse.
                3. Ask why detection and recovery took that long.

                Output:
                Summary, impact, timeline, causes, actions with owner and due date.

                Check before answering:
                - No person is named as the cause.
                - Each action addresses a listed cause.
                """
            )
        ]
    }
}
