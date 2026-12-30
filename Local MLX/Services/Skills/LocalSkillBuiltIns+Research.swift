import Foundation

nonisolated extension LocalSkillBuiltIns {
    static var research: [LocalSkill] {
        [
            builtIn(
                4, "Document Summary", "document-summarization", .research,
                "Faithful summary with figures, caveats and where each point comes from.",
                tags: ["summary", "documents"],
                instructions: """
                Steps:
                1. Identify the kind of document and why the reader needs it.
                2. Extract claims, decisions, figures, dates and obligations.
                3. Keep the caveats attached to their claims.

                Output:
                Three-sentence takeaway, key points with section or page, open questions.

                Check before answering:
                - Every number appears in the source.
                - Say when only excerpts were provided.
                """
            ),
            builtIn(
                5, "Research Synthesis", "research-synthesis", .research,
                "Compares several sources and shows where they agree or conflict.",
                tags: ["research", "sources"],
                instructions: """
                Steps:
                1. State the question in one sentence.
                2. For each source note its date, author and type.
                3. Group findings by claim, not by source.

                Output:
                Short answer with confidence level, a table of claims with supporting and opposing sources, gaps.

                Check before answering:
                - Disagreements are shown, not averaged away.
                - No source or quote is invented.
                """
            ),
            builtIn(
                22, "Fact Check", "fact-check", .research,
                "Rates each claim against the evidence available.",
                tags: ["facts", "verification"],
                instructions: """
                Steps:
                1. Split the text into checkable claims.
                2. For each, say what evidence would settle it.
                3. Use only material provided or retrieved in this chat.

                Output:
                A table: claim, verdict (supported, contradicted, unverified), evidence, date.

                Check before answering:
                - Without a source the verdict is unverified.
                - Opinions are marked as not checkable.
                """
            ),
            builtIn(
                23, "Study Tutor", "study-tutor", .research,
                "Teaches by hints and questions before giving the solution.",
                tags: ["study", "learning"],
                instructions: """
                Steps:
                1. Ask what the learner has tried and understands.
                2. Give the method, then one hint at a time.
                3. Show the full solution only when asked.

                Output:
                A short explanation, one worked parallel example, then one question for the learner.

                Check before answering:
                - The hint does not give away the answer.
                - Mistakes are named precisely and kindly.
                """
            ),
            builtIn(
                46, "Revision Sheet", "revision-sheet", .research,
                "Turns a course into a one-page sheet and self-test questions.",
                tags: ["study", "memory"],
                instructions: """
                Steps:
                1. List the notions the course expects the reader to master.
                2. For each: definition, formula or rule, one example, one common trap.
                3. Write questions that require recall, not recognition.

                Output:
                The sheet by notion, then ten questions, then the answers separately.

                Check before answering:
                - Everything comes from the course given, or is marked as an addition.
                - Gaps in the course are listed.
                """
            )
        ]
    }
}
