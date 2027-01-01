# Gauge, calibrated

Premium version of the "Gauge" direction. Mockups: `renders/d-*.jpg` (sample data).

## Direction and rationale
| Choice | Why |
| --- | --- |
| Keep palette, system type, radii 10/16/26, robot icon | The current art direction is what the author likes. |
| Reading first: replies without bubble, 720 pt column, one shadow (composer) | Quality of leading assistants comes from calm and hierarchy. |
| Two instruments, one meaning each: the **bar** measures this device's memory, the **ring** measures the conversation's context | A second memory gauge in the composer repeated the sidebar. The room left in a chat is what matters while writing. |
| The bar goes from 0 to physical memory, never rescaled | The old gauge read as a loading bar. |
| Working memory hatched, estimate outlined, limit tick | Meaning must not rely on colour. |
| Accent only for current choice, main action, gauge | It did five jobs. |
| Fit verdict is a symbol and words | Readable without colour, no pill borders. |
| Same routes and features | Redesign only. |

## Tokens
Light / dark.

| Role | Value |
| --- | --- |
| canvas | #FFFFFF / #16181C |
| sidebar, grouped | #F4F5F8 / #111316 |
| raised | #FFFFFF / #1F2228 |
| well | #F3F4F7 / #111316 |
| bubble | #EEF0F4 / #262A31 |
| selection | #E4E8EF / #2A2F38 |
| accentWash | #E8F0FD / #1B2740 |
| ink | #15171C / #F1F2F5 |
| inkSecondary | #565B67 / #A3A9B5 |
| inkTertiary | #656A76 / #949AA6 |
| accent (text, icons) | #0A5FE0 / #5B9BFF |
| accentFill (white label) | #0A5FE0 / #2A70EA |
| pressed | #084FBD / #1F6AE8 |
| success | #1B7A3D / #5FCF86 |
| warning | #8A5200 / #FFB454 |
| critical | #B3261E / #FF8A80 |
| successFill, warningFill, criticalFill (white label) | #1B7A3D, #8A5200, #B3261E / #1F7F42, #A86400, #C9372D |
| gaugeWorking | #4888EA / #3A6FC4 |
| gaugeTrack | #E1E5EC / #2E333C |
| gaugeOutline | #767C88 / #828996 |
| hairline | #DDE0E6 / #2E323A |

- Type: system text styles only. Monospaced only for measures and code. `caption2` never carries information.
- Spacing: 4, 8, 12, 16, 24, 32, 48. Rows 32 pt (Mac), 44 pt (iOS).
- Motion: quick ease-out 0.15 s, smooth 0.25 s, gauge spring 0.5 s without bounce. Never animate streaming text. Reduce Motion: values change at once.
- Increase Contrast: hairlines use gaugeOutline, tertiary ink uses secondary. Reduce Transparency: opaque surfaces.

## Components
- `MemoryGauge`: line 4 pt (rows), bar 8 pt (sidebar, panel, detail, widgets, menu bar), scale 22 pt (first launch, Runtime, site). Hidden from VoiceOver: the text beside it carries the value. Mirrors in right-to-left.
- `ContextRing`: 14 pt (composer), 28 pt (panel). Turns to the warning colour, with words, when older messages are about to be summarized.
- Gauge states: no model, loading, loaded, generating, context nearly full, over budget, exceeds memory, Apple Intelligence (hidden), unknown, stale widget.
- `MemoryLegend`, `DeviceMemoryFooter`, `ModelMemoryPanel`, `ContextMeterButton`; button styles `.gaugeRow()`, `.gaugeIcon`, `.gaugeChip`, and `localMLXProminentButton()`.
- `FitVerdictLabel`: the fit verdict in model lists, the catalogue and its detail.

## Changes from the mockups
| Mockup | Built | Why |
| --- | --- | --- |
| "Context 0.6 GB" | "Working Memory" | MLX reports active memory minus weights: context and compute buffers together. |
| Tick "Working limit 8.8 GB" | Tick "GPU Limit" on live gauges | Metal's recommended working set is measured. The 55 % / 40 % planning budget stays for models that have not run. |
| "Not used by Local MLX" | Left out | Placeholder copy; the empty track says it. |
| Memory ring in the model pill | Context ring in a readout strip under the composer | See the two instruments above. iPhone also shows the memory bar there, since its sidebar is hidden. |
| "Thought for 2 s" | "Reasoning" and its token count | The duration is not recorded. |
| Opaque sidebar | System material on Mac and iPad, `sidebar` colour in the iPhone drawer | Native look, same ink colours. |

## Before / after
Built (chat, sidebar, Models and Settings, first launch, widgets, menu bar):

| Surface | Before | After | Preserved |
| --- | --- | --- | --- |
| Sidebar, iOS drawer | Tinted selection, an icon on every chat | Neutral selection, no chat icons, History at the top, recents by date, actions on hover, memory bar at the foot, pin mark in search results | Sections, search, history |
| Conversation | Replies in bubbles, thinking expanded | No reply bubble, 720 pt column, collapsed reasoning with its token count, code header | All message actions, Compare |
| Composer | Controls and memory gauge inside the composer | Solid card over a readout strip: context state left, ring right; stop button neutral | All controls |
| Models | Grouped list with repeated memory wording | Device budget once, a thin gauge and verdict on each row, redacted placeholders while loading | Catalogue, downloads, filters, verdict logic |
| Settings | Mixed card styles, coloured icon tiles | One grouped form style, monochrome icons, memory gauge and legend in Runtime | Every setting |
| First launch | Gradient backdrop, large companion, text-only recommendation | Plain canvas, smaller companion, device memory card with the model estimate on wake, goal and model steps | Five steps, Skip, download states |
| Widgets, Live Activity | Gradient cards, coloured action tiles, memory as a number | Gauge surfaces, the device memory bar and its value, neutral actions, a notice when measures are older than 15 min | Families, actions, chat lists, app lock |
| Menu bar | GPU memory as a text row | Device memory card with the bar, restyled reply, recent chats and footer | Every action and section |

Known difference: the prompt token count is hidden while the model is unloaded.

Known limits: after quitting the app, a widget keeps the last measure until it flags it as out of date. The lock screen widget and the light Live Activity were not rendered faithfully by Xcode previews.

Planned:

| Surface | Changes | Preserved |
| --- | --- | --- |
| Website | Real screenshot, memory scale | Copy, legal pages |

## Discover
| | Decision |
| --- | --- |
| Intention | Someone choosing a model for this Mac or iPhone, unsure what will run. Verb: choose and download. Impression: calm, precise. |
| Focal point | List: what fits this device. Detail: the one action and the memory gauge. |
| Signature | The 0 to physical memory gauge with its limit tick, on top of the list and large in the detail. |
| Refused | Families / All Models tabs: one scroll. Every filter hidden in a menu: visible chips, the menu keeps the rest. Stacked cards with the download inside one: title, action, gauge, facts, disclosures. |

Variants: A, one scroll in a list and detail (picks, families, models). B, a gallery of cards with the detail in a sheet. A is kept: sizes and verdicts compare in an aligned column, a grid reads as a store template.

```
list                                detail
[search]                  [filter]  [icon] Title / author, quantization
This Mac has 16 GB. ... 8.8 GB      [ Download 4.6 GB ]
[======gauge==========|------]      Memory on this Mac      about 5.8 GB
[Fits][Vision][Code][...]           [=========large gauge===|-----]
Recommended / Families / Models     verdict, facts, about, technical, files
```

## Project documents (app v2, lot 5)
| | Decision |
| --- | --- |
| Intention | Someone with a few files, who wants an answer from them without wondering whether they were read. Verb: drop, then ask. Impression: calm, precise. |
| Focal point | The question field, above the files. |
| Signature | Each file says how much of it is searchable, with the 4 pt line while it is being indexed. |
| Refused | A separate search panel explaining BM25: one field, Ask and Find. A spinner over the whole screen during an import: one row per file being read. A second screen for project files: the project sheet adds them in place. |

Variants: A, one column (question, matches, documents). B, files on the left and answers on the right. A is kept: B repeats the chat and does not fit an iPhone.

## Implementation batches
Batches 1 to 9 are done. Batches 4 and 5 were the packages in `../chat-sidebar-packages.md`, which also orders the others.

1 tokens and contrast · 2 gauge and tests · 3 live memory · 4 sidebar and composer · 5 conversation and compare · 6 models · 7 settings · 8 first launch and states · 9 widgets and menu bar · 10 website.

## Open questions
1. Website: build on the unmerged `site-refonte-2026-12`?
2. The 40 % memory budget on iPhone may be too strict.
4. Placeholders to confirm: "Not used by Local MLX", "about", the budget sentence, model card text, "Updated 12 min ago".
5. Not included without approval: project page, measured speed per model.
