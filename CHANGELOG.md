# Changelog

All notable user-facing and architectural changes to **Local MLX** are documented in this file.

## [1.1.0] - 2026-12-14 (Pending Release Authorization)

### Added
- **Model-Independent Conversations**: Conversations, branches, transcripts, attachments, and metadata open immediately regardless of whether a model is loaded, unloaded, switched, missing, or deleted. On-demand loading triggers only when sending or regenerating a message.
- **Native Skills Center**: User-facing reusable skills platform supporting `SKILL.md` frontmatter, 10 built-in MIT-licensed skills, `.md` / folder / `.zip` / explicit GitHub URL preview imports, duplicate/export/edit flows, progressive context budgeting (`LocalSkillContextBudget`), non-executing script warnings, and `/skill` composer autocomplete.
- **Expanded MCP & Integrations Center**: Categorized integration catalog (`Files & Documents`, `Development`, `Productivity`, `Research`, `Data`) with 8 curated disabled-by-default presets, conservative `LocalModelToolCallingSupport` model compatibility classification, built-in vs. external capability distinction, schema inspection, and secret-redacted JSON configuration import/export.
- **Reproducible MLX Benchmark Suite & Diagnostics**: Permanent `MLXBenchmarkHarnessTests` + `docs/BENCHMARKS.md` documentation + in-app **Run 5-Profile Suite** (`PerformanceDashboardSheet`) capturing Debug (`-Onone`) vs. Release (`-O`) metadata, sustained generation (up to 2,048 tokens), first generated vs. first visible token latency, and independent wall-clock decode speed.
- **Dedicated Changelog & Skills Docs**: Added `CHANGELOG.md` and `docs/SKILLS.md`.

### Changed
- **Apple-Native UI & System Settings Redesign**: Redesigned `AppSettingsView` into a searchable macOS System Settings-style grouped `Form` split interface across 10 clean sections; refined sidebar model status (`Selected`, `Unloaded`, `Loading`, `Ready`, `Generating`, `Not Installed`), ready state suggestions, and non-blocking inline banners replacing blocking `"Couldn't Load Model"` / modal alert errors.
- **Hugging Face Download Progress Pipeline**: Replaced raw SDK counter leakage (`"Downloading <bytes> of <bytes>"`) with sanitized file labels, decimal precision below `1%` (`0.3%`), 10-second sliding-window EMA transfer speed, honest `"Calculating speed..."` fallback until sufficient samples exist, and separate `Preparing`, `Resolving Files`, `Downloading`, `Verifying`, and `Installing` stages.
- **Website & International Open-Source Docs**: Updated `README.md`, `CONTRIBUTING.md`, `SECURITY.md`, and `website/` to professional international English with new Phase 4 screenshots and honest Debug-vs-Release benchmark reporting.

### Security & Quality
- Enforced ZIP pre-extraction path traversal, symlink, file-count, and payload size checks in `LocalSkillImporter`.
- Treated imported skills strictly as untrusted prompt context with static detection (never execution) of bundled scripts.
- Redacted sensitive flags/tokens (`--token`, `API_KEY=`, etc.) during MCP configuration export and rejected non-loopback HTTP servers on import.
- Removed unused `LocalMLXGlassContainer` dead helper and hardened strict UTF-8 `Data` conversions in `LocalSkillStore` and `SkillsCenterView`.

## [1.0] - Baseline Release
- Native macOS, iOS, and iPadOS Swift 6 + `mlx-swift-lm` workstation with adaptive Metal wired memory budgets, 5 performance profiles, Swift Charts telemetry dashboard, O(L) Markdown + hardened `WKWebView` artifacts, local RAG workspaces (`PDFKit`, `Vision`, BM25 + `NLEmbedding`), loopback OpenAI-compatible Local API (`127.0.0.1`), initial MCP client support, App Intents, Widgets, and opt-in iCloud Drive conversation sync.
