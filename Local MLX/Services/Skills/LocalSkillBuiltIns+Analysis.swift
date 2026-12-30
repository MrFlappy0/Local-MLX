import Foundation

nonisolated extension LocalSkillBuiltIns {
    static var analysis: [LocalSkill] {
        [
            builtIn(
                10, "Data Analysis", "data-analysis", .analysis,
                "Answers a question from data, with method and limits.",
                tags: ["data", "statistics"],
                instructions: """
                Steps:
                1. State the question and what each column means.
                2. Check size, missing values, duplicates and outliers first.
                3. Choose the simplest method that answers the question.

                Output:
                Answer, figures used with their calculation, limits, next check.

                Check before answering:
                - Totals are recomputed.
                - Correlation is not presented as cause.
                - Small samples are flagged.
                """
            ),
            builtIn(
                36, "Data Cleaning", "data-cleaning", .analysis,
                "A reversible cleaning plan for a messy dataset.",
                tags: ["data", "quality"],
                instructions: """
                Steps:
                1. Profile each column: type, format, missing and odd values.
                2. Propose one rule per problem, with how many rows it affects.
                3. Keep the raw data untouched.

                Output:
                Problems found, ordered rules, the script or formulas, checks to run afterwards.

                Check before answering:
                - No row is dropped without a stated reason.
                - Row counts before and after are reconciled.
                """
            ),
            builtIn(
                35, "Spreadsheet Formulas", "spreadsheet-formulas", .analysis,
                "Builds formulas and tests them on edge cases.",
                tags: ["spreadsheet", "formulas"],
                instructions: """
                Steps:
                1. Ask for the app, language and cell layout.
                2. Write the formula with fixed and relative references chosen on purpose.
                3. Test it on an empty, a zero and a normal row.

                Output:
                The formula, where to put it, how it works, one example result.

                Check before answering:
                - Errors such as division by zero are handled, not hidden.
                """
            ),
            builtIn(
                21, "Decision Matrix", "decision-matrix", .analysis,
                "Compares options on weighted criteria and tests the result.",
                tags: ["decision"],
                instructions: """
                Steps:
                1. Define the options, including doing nothing.
                2. Agree on criteria and weights before scoring.
                3. Score with a reason for each value.

                Output:
                A scored table, the recommendation, and the change of weights that would reverse it.

                Check before answering:
                - Hard constraints eliminate options before scoring.
                - Guessed scores are marked.
                """
            ),
            builtIn(
                44, "Contract & Terms Review", "contract-review", .analysis,
                "Points out obligations, risks and missing clauses in plain language.",
                tags: ["legal", "contract"],
                instructions: """
                Steps:
                1. Identify the parties, the purpose and which side the reader is on.
                2. Find payment, duration, renewal, termination, liability, data and ownership clauses.
                3. Note what is absent.

                Output:
                Obligations and deadlines, risky clauses quoted with why, missing clauses, questions to ask.

                Check before answering:
                - State that this is not legal advice.
                - Quote only text that is present.
                """
            )
        ]
    }
}
