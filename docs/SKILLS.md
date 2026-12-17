# Local MLX Skills Specification

**Skills** in Local MLX are reusable Markdown instruction packages stored locally that augment system prompts for coding, writing, research, analysis, planning, and workflows—with **zero script execution**.

## Built-In Skills (`10` Included Across `7` Categories)

| Category | Built-In Skills |
|---|---|
| **Development** | `Swift & SwiftUI Engineering`, `Code Review`, `Systematic Debugging` |
| **Research** | `Document Summarization`, `Research Synthesis` |
| **Writing** | `Technical Documentation`, `Writing Polish`, `Translation` |
| **Productivity** | `Structured Planning` |
| **Analysis** | `Data Analysis` |
| **Planning** | Available category for user and imported planning workflows |
| **Custom** | Default category for custom and imported skills |

## File Format & Frontmatter

A skill is defined by a Markdown file (typically `SKILL.md` in a folder/archive, or any `.md` / `.markdown` file) with optional YAML frontmatter:

```markdown
---
name: Code Review
description: Structured defect-first review covering correctness, concurrency, and security.
category: development
version: 1.0
author: Local MLX
tags: [swift, review, quality]
---

Review changes methodically before suggesting refactors:
1. Identify correctness, race-condition, or security bugs first.
2. Flag behavioral regressions with exact file paths and line numbers.
3. Keep recommendations minimal and verifiable.
```

## Prompt Injection & Context Budget

- Enabled global or conversation-specific skills are concatenated cleanly into the conversation's system prompt (`LocalSkill.defaultMaxCharacters`).
- **Budget Ceiling**: **12,000 characters** (`~3,000` estimated tokens) per assembled skill context block.
- Skills exceeding the active character budget show a clear truncated/budget notice in Skills Center and Chat Inspector so prompts never silently overflow model context windows.

## Import Sources & Security Boundaries

Local MLX supports creating skills in-app or importing from:
1. **Single Markdown File** (`.md`, `.markdown`)
2. **Local Folder** containing `SKILL.md` and optional non-executable reference files
3. **ZIP Archive** (`.zip`) inspected safely before extraction
4. **GitHub Raw URL / Repository Link**

All imports pass through `LocalSkillImporter` (`LocalSkillStore.swift`) and present a safety preview (`SkillImportPreviewSheet`) before saving:
- **Zero Script Execution**: Executable files (`.sh`, `.zsh`, `.bash`, `.py`, `.rb`, `.js`, `.ts`, `.swift`, `.command`, `.exe`, `.bat`, `.ps1`, `.pl`) are detected, surfaced to the user, excluded from storage, and **never executed**.
- **Archive Safety Limits**: ZIP imports pre-scan entries without following symlinks and enforce a **5 MB (`5 MiB`)** maximum package size, **60** maximum archive entries, path-traversal prevention, and a **512 KB** limit per reference file.
- **Allowed Reference Extensions**: `.md`, `.markdown`, `.txt`, `.json`, `.yaml`, `.yml`.
- **Network Isolation for GitHub Imports**: Uses `GitHubNoRedirectDelegate` (HTTP redirects blocked) and enforces the **512 KB** fetch cap on raw Markdown files.
- **No OS Permissions**: Skills inject text instructions only; they cannot read arbitrary files, spawn processes, or make network calls.

See [SECURITY.md](../SECURITY.md) for the broader Local MLX privacy and sandbox model.
