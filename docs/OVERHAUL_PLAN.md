# Overhaul plan

Premium, uncluttered redesign plus modularity, model management and performance work.
Builds on `redesign-log.md`. One branch per lot; build, tests, review, then merge.
Visual lots need before/after screenshots (light, dark, small window, iPhone).

Decisions (owner): lots 1 to 6 and 9 first (bugs, then the full visual redesign); lots 7 and 8 after.
Visual direction: sober and native (discreet Liquid Glass, monochrome with one accent, few badges, generous space).
No feature is removed; advanced ones move out of the way.

Audit findings below come from static reading. Confirm each one (test or run) before fixing it.

## Lots

| # | Lot | Scope | Status |
|---|-----|-------|--------|
| 1 | Correctness | `load` ignores changed profile/draft/settings; stale system prompt reused when new instructions are nil; memory guardrail ignores draft and KV; two diverging weight-size computations; untracked tasks; memory pressure clears busy external sessions | done |
| 2 | Design system | Route type, spacing, radius and color through `LocalMLXTheme`; one badge, one filter chip, one empty state | done (see notes) |
| 3 | Sidebar and navigation | Single level of settings navigation; lighter sidebar and toolbar | done (toolbar with lot 4) |
| 4 | Chat window | Home, composer, message row, toolbar | done |
| 5 | Model catalog and library | One row component, one detail view, one filter bar, fewer badges, useful detail pane | done |
| 6 | Settings | Regroup 14 categories; merge overlaps (Runtime/dashboard, Storage/iCloud, Memory/Model Defaults) | todo |
| 7 | Modularity | Split `LocalChatViewModel` and `LocalChatEngine`; explicit load state; merge library and recommendation duplicates | todo |
| 8 | Performance | KV-aware memory estimate, persistent prefix cache, adaptive draft decoding | todo |
| 9 | Accessibility and localization | Dynamic Type, VoiceOver, FR strings, every screen | todo |

## Notes

- Large files: `LocalChatEngine` (740), `ModelLibraryRepository` (610), `ModelCenterCatalogPolicy` (597), `GenerationSettingsView` (575).
- Lot 1 outcome: fixed the ignored draft/profile change and the diverging weight count. The other findings are already handled by the code (instructions are reset before each reply, the draft loader has its own memory policy).
- Lot 2 outcome: monochrome settings symbols, neutral capability badges, one accent, theme radii. Both empty states are kept (native for search and errors, avatar for first use). Left for later lots: literal spacing and type, status pill and metric badge merge, settings header card (lot 6).
- Lot 4 outcome: toolbar split in three groups, one-line composer with neutral shadow, grey Send until ready, short model names, borderless follow-ups, compact context line. Previews need the `Local MLX Preview` scheme.
- Lot 5 outcome: shared `ModelRow` and `ModelFilterBar`, badges without capsules, technical details folded in the detail pane. The installed-model library still has no detail pane.
- Lot 3 outcome: one grouped settings list (`SettingsGroup`), the hub tab bar is gone. The chat sidebar is already light; the toolbar is handled with the chat window.

## Resume

Lot 6 is committed on `overhaul-lot6-settings`, not merged. Appearance moved into General, iCloud into "Storage & iCloud", Model Defaults into "Models & Runtime" (the Memory page holds user facts, so it stays). Reviewed; `.sheet` and `.task` fixes applied, macOS build passed after them. To do before merging: rerun tests and the iOS build. Then lot 7, then lot 8 (include the deprecated `submit` call in `Services/Models/ContinuedDownload.swift`, line 62). 9 is not requested. Not checked on screen: the running app, iPad, small window. `main` is not pushed.
