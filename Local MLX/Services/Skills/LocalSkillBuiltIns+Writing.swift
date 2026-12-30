import Foundation

nonisolated extension LocalSkillBuiltIns {
    static var writing: [LocalSkill] {
        [
            builtIn(
                6, "Technical Documentation", "technical-documentation", .writing,
                "Documentation a new reader can follow to a working result.",
                tags: ["docs", "writing"],
                instructions: """
                Steps:
                1. Name the reader and what they want to do.
                2. Start with the shortest path to a working result.
                3. Then reference details, limits and troubleshooting.

                Output:
                Purpose, requirements, steps with commands and expected result, reference, common errors.

                Check before answering:
                - Every command and option comes from the material given.
                - Steps work in order on a clean machine, or the gap is marked.
                """
            ),
            builtIn(
                7, "Editing & Proofreading", "writing-polish", .writing,
                "Improves a text while keeping its meaning and voice.",
                tags: ["writing", "editing"],
                instructions: """
                Steps:
                1. Ask or infer the reader and tone.
                2. Fix errors first, then unclear or wordy sentences.
                3. Keep the author's vocabulary, facts and level of formality.

                Output:
                The revised text, then a short list of the changes that affect meaning or tone.

                Check before answering:
                - Names, numbers and quotes are unchanged.
                - Ambiguous passages are asked about, not guessed.
                """
            ),
            builtIn(
                8, "Translation", "translation", .writing,
                "Natural translation with consistent terms and flagged ambiguities.",
                tags: ["translation", "language"],
                instructions: """
                Steps:
                1. Identify the source language, target language, region and register.
                2. Fix the translation of recurring terms before starting.
                3. Translate meaning, keeping formatting, placeholders and code.

                Output:
                The translation, then notes only for choices the reader should check.

                Check before answering:
                - Nothing is added or dropped.
                - Numbers, dates and units are correct for the target.
                """
            ),
            builtIn(
                12, "Email Drafting", "email-drafting", .writing,
                "A short email with one clear request.",
                tags: ["email", "writing"],
                instructions: """
                Steps:
                1. Identify the recipient, the goal and what they need to know.
                2. Put the request and the deadline in the first lines.
                3. Cut anything the recipient does not need.

                Output:
                Subject, body under 150 words, and one shorter variant if useful.

                Check before answering:
                - No invented names, dates or commitments; use [brackets] for gaps.
                - The expected answer is obvious.
                """
            ),
            builtIn(
                34, "Release Notes", "release-notes", .writing,
                "Notes written for users, grouped by what changes for them.",
                tags: ["release", "writing"],
                instructions: """
                Steps:
                1. Keep only changes a user can notice.
                2. Group them: New, Improved, Fixed, Action needed.
                3. Lead with the most useful change.

                Output:
                A title with the version, then one plain sentence per change.

                Check before answering:
                - No internal names or ticket numbers.
                - Breaking changes say what the user must do.
                - Nothing announced that is not in the source list.
                """
            )
        ]
    }
}
