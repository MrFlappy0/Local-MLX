# Gauge, calibrated

Premium version of the "Gauge" direction. Mockups: `renders/d-*.jpg` (sample data).

## Direction and rationale
| Choice | Why |
| --- | --- |
| Keep palette, system type, radii 10/16/26, robot icon | The current art direction is what the author likes. |
| Reading first: replies without bubble, 720 pt column, one shadow (composer) | Quality of leading assistants comes from calm and hierarchy. |
| One gauge per screen, on a scale from 0 to physical memory, never rescaled | The old gauge read as a loading bar and was repeated. |
| Context hatched, estimate outlined, limit tick | Meaning must not rely on colour. |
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
| gaugeContext | #4888EA / #3A6FC4 |
| gaugeTrack | #E1E5EC / #2E333C |
| gaugeOutline | #767C88 / #828996 |
| hairline | #DDE0E6 / #2E323A |

- Type: system text styles only. Monospaced only for measures and code. `caption2` never carries information.
- Spacing: 4, 8, 12, 16, 24, 32, 48. Rows 32 pt (Mac), 44 pt (iOS).
- Motion: quick ease-out 0.15 s, smooth 0.25 s, gauge spring 0.5 s without bounce. Never animate streaming text. Reduce Motion: values change at once.
- Increase Contrast: hairlines use gaugeOutline, tertiary ink uses secondary. Reduce Transparency: opaque surfaces.

## Components
- `MemoryGauge`: line 4 pt (rows), bar 8 pt (sidebar, panel, detail, widgets, menu bar), scale 24/20 pt (first launch, Runtime, site). One VoiceOver element; mirrors in right-to-left.
- Gauge states: no model, loading, loaded, generating, context nearly full, over budget, exceeds memory, Apple Intelligence (hidden), unknown, stale widget.
- `MemoryLegend`, `FitVerdictLabel`, `DeviceMemoryFooter`, `ModelMemoryPanel`, composer with model pill and memory ring.

## Before / after
| Surface | Changes | Preserved |
| --- | --- | --- |
| Sidebar | Neutral selection, no row icons, memory foot | Sections, search, history |
| Conversation | No reply bubble, collapsed thinking, code header | All message actions, Compare |
| Composer | Memory ring in model pill, context as text | All controls |
| Models | Device budget once, gauge on selected row, redacted loading | Catalogue, verdict logic |
| Settings | Monochrome icons, Scale in Runtime | All groups and pages |
| First launch | Plain canvas, device memory as focal point | Five steps, Skip |
| Widgets, menu bar | Same bar everywhere | Families, actions |
| Website | Real screenshot, memory scale | Copy, legal pages |

## Implementation batches
1 tokens and contrast · 2 gauge and tests · 3 live memory · 4 sidebar and composer · 5 conversation and compare · 6 models · 7 settings · 8 first launch and states · 9 widgets and menu bar · 10 website.

## Open questions
1. Website: build on the unmerged `site-refonte-2026-12`?
2. Merge `overhaul-lot6-settings` before batch 7?
3. The 40 % memory budget on iPhone may be too strict.
4. Placeholders to confirm: "Not used by Local MLX", "about", the budget sentence, model card text, "Updated 12 min ago".
5. Not included without approval: project page, measured speed per model.
