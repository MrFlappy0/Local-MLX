# Codex & Agent Instructions — Local MLX

Before any non-trivial change, read [Agent.md](Agent.md), check the current Git status, and open the relevant skill in `.agents/skills`. Those files provide product context; the actual Swift code and Xcode configuration in the repository remain the source of truth.

- Preserve all pre-existing uncommitted changes in the working tree. Do not revert, clean, or rewrite unrelated files.
- Keep the application UI, default source strings, and documentation in professional English while preserving existing valid French translations in `Localizable.xcstrings`. Preserve local inference, file privacy, and history/model integrity.
- For Swift and MLX logic, follow `local-mlx-swift-engineering`. For interface work, follow `local-mlx-interface-design` and `swiftui-expert-skill`.
- Work within the requested scope. No commit, push, tag, deployment, release, account change, or production iCloud operation is implicit.
- When validation is requested, run the most targeted check and report the exact results and any unexecuted checks.
