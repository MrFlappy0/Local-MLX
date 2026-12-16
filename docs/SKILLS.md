# Local MLX Skills Guide

Local MLX includes a native **Skills Center** allowing users and developers to organize, create, import, and apply reusable Markdown-based instruction skills (`SKILL.md`) across local conversations.

> **Important distinction**: User-facing skills inside Local MLX provide reusable system instructions and bounded supporting text references. They never execute arbitrary shell commands, scripts, or autonomous agent loops on your machine.

---

## Built-In Skills (MIT Licensed)

Local MLX ships with **10 curated original MIT-licensed built-in skills**:

| Skill | Category | Focus |
|---|---|---|
| Swift & SwiftUI Engineering | Development | Swift 6 concurrency, `@Observable`, Apple-native UI patterns |
| Code Review | Development | Defect-first review prioritizing correctness, security, and maintainability |
| Systematic Debugging | Development | Hypothesis-driven root-cause analysis before proposing fixes |
| Document Summarization | Knowledge | Faithful executive summaries grounded in provided sources |
| Research Synthesis | Knowledge | Cross-source comparison separating verified facts from inferences |
| Technical Documentation | Writing | Developer guides with accurate prerequisites, steps, and edge cases |
| Writing Polish | Writing | Clarity, conciseness, and tone improvements while preserving voice |
| Translation | Writing | Idiomatic, domain-accurate translation retaining formatting |
| Structured Planning | Planning | Sequenced implementation plans with explicit risks and verification steps |
| Data Analysis | Analysis | Rigorous inspection of CSV/JSON/metrics tables without extrapolating |

Built-in skills can be enabled/disabled, favorited, duplicated into custom editable skills, or exported as `.md`.

---

## Supported `SKILL.md` Format

Local MLX supports a clean, portable subset of the Agent Skills Markdown convention:

```markdown
---
name: Swift Testing Reviewer
description: Reviews Swift Testing suites for isolation, determinism, and assertion clarity.
version: 1.0.0
author: Example Author
category: development
tags: swift, testing, quality
tools: read_only
---

# Instructions

Review all Swift Testing suites using these checks:
- Verify isolated temporary directories for disk tests.
- Ensure no live network dependencies exist in unit tests.
```

### Supported Metadata Fields
- **Frontmatter (`--- ... ---`)**: `name`, `description`, `version`, `author`, `category`, `tags` (inline array `[a, b]` or comma-separated), and optional `tools` / `allowed-tools`.
- **Markdown Fallbacks**: If YAML frontmatter is omitted, Local MLX derives the skill title from the first `# Heading` or filename and uses the document body as instructions.
- **Supporting Resources**: When importing a directory or `.zip` archive, readable Markdown/text files in `references/`, `templates/`, or alongside `SKILL.md` are imported as bounded `LocalSkillReference` items.

### Unsupported Conventions
- Executable scripts (`scripts/`, `.sh`, `.py`, `.js`, `.rb`, `.command`, `.zsh`, `.bash`, binaries) are **never executed**. If present in an imported folder or archive, they are detected, listed clearly under **Unsupported Executable Scripts**, and excluded from model prompts.
- External MCP tool execution or shell tool authorization is **never granted** by a skill's metadata. Any actual tool call always passes through Local MLX's MCP server enablement and explicit user approval workflow.

---

## Safe Import Formats

1. **Single `.md` / `SKILL.md` File**: Parses metadata and shows an interactive **Import Preview** before saving.
2. **Local Skill Folder (macOS & iOS)**: Inspects `SKILL.md` + bounded supporting `.md`/`.txt`/`.json`/`.csv` files inside the selected directory (resolving symlinks strictly inside the root directory and skipping hidden directories).
3. **ZIP Package (macOS)**: Validates archive entries **prior to extraction** using `/usr/bin/unzip -Z -1` and `/usr/bin/unzip -l` to reject:
   - Path traversal (`..`, absolute paths, backslashes).
   - Malicious symlinks or oversized uncompressed payloads (`> 15 MB` or `> 64` entries).
4. **Public GitHub URL (Explicit User-Approved Download)**: Converts standard `github.com/<owner>/<repo>/blob/.../SKILL.md` or `raw.githubusercontent.com` HTTPS URLs, requires explicit user preview approval before saving, and enforces a 1 MB text cap.

Duplicate imports are safely detected by name or ID so accidental re-imports can update, duplicate cleanly, or cancel without overwriting unrelated skills.

---

## Progressive Context Budgeting & Usage

To protect smaller context windows and preserve prompt quality:

- **Progressive Disclosure**: Active skills are selected intentionally per conversation (via the composer **Skills** menu or `/skill <name>` autocomplete) rather than injecting every installed skill into every prompt.
- **Token Budgeting**: `LocalSkillContextBudget` estimates tokens (`~4 chars/token`) and trims optional supporting references cleanly within the budget (default `1,800` tokens across active skills).
- **Zero Side Effects on Selection**: Enabling or attaching a skill updates conversation metadata cleanly without loading model weights into GPU memory.
- **Local-First Storage**: Skills are stored atomically in Application Support on the local device; secrets, scripts, and external credentials are never exported or synced.
