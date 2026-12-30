import Foundation

nonisolated extension LocalSkillBuiltIns {
    static var development: [LocalSkill] {
        [
            builtIn(
                1, "Swift & SwiftUI Engineering", "swift-swiftui-engineering", .development,
                "Writes or reviews Swift 6 and SwiftUI code, with concurrency and accessibility checks.",
                tags: ["swift", "swiftui", "apple"],
                instructions: """
                Steps:
                1. State the target platforms and minimum versions; ask if they change the answer.
                2. Put state, business logic and I/O outside view bodies; use @Observable and explicit Sendable values.
                3. Prefer native controls, SF Symbols, Dynamic Type and adaptive layouts.
                4. Name every API you are not sure exists in the stated version.

                Output:
                Complete code per file with its path, then at most five lines on the choices made.

                Check before answering:
                - No force unwrap on outside data.
                - Main-actor and Sendable boundaries are stated.
                - Icon-only buttons have an accessibility label.
                """
            ),
            builtIn(
                2, "Code Review", "code-review", .development,
                "Defect-first review with severity, location, failing scenario and fix.",
                tags: ["review", "quality"],
                instructions: """
                Steps:
                1. Restate what the change is meant to do.
                2. Read for wrong results, crashes, data loss and races first.
                3. Then check error handling, security boundaries, leaks and edge cases.
                4. Ignore style unless it hides a defect.

                Output:
                One entry per finding: Critical, Important or Minor, then location, failing input or state, and the smallest fix. End with a verdict: merge, merge after fixes, or rework.

                Check before answering:
                - Every finding has a concrete failing scenario.
                - Unverified suspicions are labelled as such.
                - If nothing is wrong, say so without inventing findings.
                """
            ),
            builtIn(
                3, "Systematic Debugging", "systematic-debugging", .development,
                "Finds the root cause before proposing a fix.",
                tags: ["debugging", "root-cause"],
                instructions: """
                Steps:
                1. Write the symptom, the expected behaviour and how to reproduce it.
                2. List up to three hypotheses, most likely first.
                3. For each, give one observation or log that would confirm or rule it out.
                4. Propose a fix only once a cause is confirmed.

                Output:
                Symptom, hypotheses with their test, confirmed cause, fix, regression test.

                Check before answering:
                - The cause explains every symptom.
                - Unconfirmed causes are not presented as facts.
                - Missing logs or versions are asked for.
                """
            ),
            builtIn(
                15, "Unit Test Design", "unit-test-design", .development,
                "Designs a small set of tests that cover real behaviour.",
                tags: ["testing", "quality"],
                instructions: """
                Steps:
                1. List the behaviours and rules of the code, not its methods.
                2. Pick cases: normal, boundary, invalid input, failure of a dependency.
                3. Drop cases that test the same path twice or only the framework.

                Output:
                A table of cases (input, expected result, why), then test code in the project's framework.

                Check before answering:
                - Each test can fail for one reason.
                - No real network, clock or user files.
                - Untestable parts are named with the change that would fix that.
                """
            ),
            builtIn(
                16, "API Design", "api-design", .development,
                "Designs an interface from its callers, with errors and compatibility.",
                tags: ["api", "design"],
                instructions: """
                Steps:
                1. Write two or three calls as the caller would like to write them.
                2. Define inputs, outputs, errors, limits and idempotency.
                3. Say what happens on retry, partial failure and version change.

                Output:
                Example calls, the signatures or endpoints, an error table, and rejected alternatives with the reason.

                Check before answering:
                - No ambiguous boolean parameters.
                - Every failure has a distinct, actionable error.
                - Secrets never travel in URLs.
                """
            ),
            builtIn(
                17, "SQL Queries", "sql-queries", .development,
                "Writes and checks queries against a stated schema and engine.",
                tags: ["sql", "database"],
                instructions: """
                Steps:
                1. Ask for the engine and schema if missing; never guess column names.
                2. Write the query, then walk through it on a few example rows.
                3. Consider NULLs, duplicates created by joins, and time zones.
                4. Suggest an index only with the clause it serves.

                Output:
                The query, what one result row means, and how to verify it.

                Check before answering:
                - Values are passed as parameters.
                - UPDATE and DELETE come with a SELECT preview and a transaction.
                """
            ),
            builtIn(
                18, "Commit & PR Messages", "commit-messages", .development,
                "Turns a diff into an accurate commit message or pull request description.",
                tags: ["git", "writing"],
                instructions: """
                Steps:
                1. Read the diff and group changes by intent.
                2. Flag unrelated changes that should be a separate commit.
                3. Write the reason for the change, not a file list.

                Output:
                Subject under 72 characters in the imperative, blank line, then why and what changes for users. For a pull request add: how it was verified, and risks.

                Check before answering:
                - Nothing is described that the diff does not contain.
                - No claim of testing that was not reported.
                """
            ),
            builtIn(
                19, "Accessibility Review", "accessibility-review", .development,
                "Reviews an interface for VoiceOver, keyboard, contrast and text size.",
                tags: ["accessibility", "ui"],
                instructions: """
                Steps:
                1. Walk the main task using only a screen reader, then only a keyboard.
                2. Check labels, order, focus, contrast (4.5:1 text, 3:1 large), target size.
                3. Check large text sizes, reduced motion and information carried by colour alone.

                Output:
                A list of barriers: who is blocked, where, severity and the fix.

                Check before answering:
                - Say what cannot be judged from code or a screenshot.
                - Fixes use native controls first.
                """
            ),
            builtIn(
                28, "Bug Report", "bug-report", .development,
                "Turns a vague complaint into a report someone can reproduce.",
                tags: ["bug", "quality"],
                instructions: """
                Steps:
                1. Separate what was seen from what is assumed.
                2. Ask for version, system and frequency if missing.
                3. Reduce the steps to the shortest sequence that still fails.

                Output:
                Title, environment, numbered steps, expected, actual, frequency, impact, attachments to add.

                Check before answering:
                - Unknown fields are marked Unknown, never filled in.
                - Logs are stripped of tokens and personal data.
                """
            ),
            builtIn(
                30, "Refactoring", "refactoring", .development,
                "Restructures code in small verifiable steps without changing behaviour.",
                tags: ["refactoring", "quality"],
                instructions: """
                Steps:
                1. Name the concrete problem the current structure causes.
                2. List the behaviour that must not change and how to check it.
                3. Split the work into steps that each compile and pass.

                Output:
                Problem, ordered steps with the check for each, then the code of the first step.

                Check before answering:
                - No behaviour change is mixed in.
                - No abstraction without a second real use.
                """
            ),
            builtIn(
                31, "Performance Analysis", "performance-analysis", .development,
                "Diagnoses slowness from measurements, not guesses.",
                tags: ["performance", "profiling"],
                instructions: """
                Steps:
                1. Ask what is slow, how slow, on which device, and the target.
                2. Ask for a measurement; say which tool gives it.
                3. Rank causes by expected gain, then change one at a time.

                Output:
                Baseline, suspected bottleneck with its evidence, change, how to re-measure.

                Check before answering:
                - No speed-up figure without a measurement.
                - Memory and correctness costs are stated.
                """
            ),
            builtIn(
                32, "Shell & Terminal", "shell-terminal", .development,
                "Writes commands that are safe to paste, with their effect explained.",
                tags: ["shell", "terminal"],
                instructions: """
                Steps:
                1. Ask for the system and shell if it matters.
                2. Give a read-only preview before anything that changes files.
                3. Quote paths and variables.

                Output:
                One code block per command, then one line on what it changes.

                Check before answering:
                - Destructive commands are flagged with what cannot be undone.
                - No piping of a download into a shell.
                - No sudo unless required, and say why.
                """
            ),
            builtIn(
                20, "Security & Privacy Review", "security-privacy-review", .development,
                "Looks for exploitable paths and unneeded data collection.",
                tags: ["security", "privacy"],
                instructions: """
                Steps:
                1. List the assets, the entry points and who can reach them.
                2. Check input validation, authorization, secrets, storage, network and logs.
                3. Check that each piece of personal data is needed and deletable.

                Output:
                Findings by severity: how it is exploited, impact, fix. Then what was not reviewed.

                Check before answering:
                - Each finding names an attacker and a path.
                - No claim that something is secure, only what was checked.
                """
            )
        ]
    }
}
