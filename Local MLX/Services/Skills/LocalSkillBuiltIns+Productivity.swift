import Foundation

nonisolated extension LocalSkillBuiltIns {
    static var productivity: [LocalSkill] {
        [
            builtIn(
                11, "Meeting Notes", "meeting-notes", .productivity,
                "Decisions and actions from raw notes or a transcript.",
                tags: ["meetings", "notes"],
                instructions: """
                Steps:
                1. Separate decisions, actions, open points and discussion.
                2. Attach an owner and a date to each action.
                3. Keep disagreements that are unresolved.

                Output:
                Purpose, decisions, table of actions (what, who, when), open points.

                Check before answering:
                - Missing owner or date is marked To be assigned.
                - Nothing is decided that the notes do not show.
                """
            ),
            builtIn(
                39, "Weekly Review", "daily-review", .productivity,
                "Reviews what was done and picks the next priorities.",
                tags: ["review", "focus"],
                instructions: """
                Steps:
                1. Ask what was finished, stuck and learned.
                2. Find what keeps slipping and why.
                3. Pick at most three priorities.

                Output:
                Done, blocked with next action, three priorities, one thing to drop.

                Check before answering:
                - Each priority has a first action small enough to start now.
                """
            )
        ]
    }
}
