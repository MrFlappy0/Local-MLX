# Interface Redesign Plan

Status: the `claude/magical-ritchie-n5khbl` branch, `origin/main` and the audit branch are all merged into local `main`. The redesign foundations and the chat screen work are in `main`. Each remaining lot still needs a macOS and iOS build, and a visual review on device, before the next step starts.

Verified on local `main` after the merge: macOS build, iOS Simulator build and macOS tests pass.

## Scope

The redesign covers the whole app, not only the chat:

- Sidebar and navigation on macOS, iPhone, and iPad
- Chat (transcript, composer, header, inspector)
- Models (library and Model Center)
- Discover
- Documents (workspaces)
- Skills
- Compare
- Settings
- Menu bar popover and secondary windows (rename, assign project, sheets)

The view layer is about 11,500 lines under `Local MLX/Views`. The largest files are `ChatView.swift` (1,351), `SkillsCenterView.swift` (941), `TelemetryChartView.swift` (735), `ModelCenterView.swift` (744), and `ChatInspectorView.swift` (671).

## Merge notes

- The earlier "done" list referred to commits that were on `origin/claude/magical-ritchie-n5khbl`, not on local `main`. They are now in `main`.
- Theme conflict: the claude branch's `LocalMLXTheme.swift` (`Radius`, `Typography`, `Motion`, `ChatStyle`) was kept. The local token commit (`3ccee97`) it replaced was dropped.
- The audit branch's theme tweaks (radii 8/12/16, `systemBackground`, shadow removed from the surface modifier) were not applied. They are superseded by the redesign theme. Revisit them only if the visual review asks for it.
- Compile fixes made during the merge: `PerformanceDashboardSheet.init` now accepts `benchmarkHistoryStore` (defaults to `.shared`), and the `ChatToolbarRulesTests` suites are `@MainActor`, as the other suites are.

## Foundations (done in the claude branch)

1. `LocalMLXTheme`: `Radius`, `Typography`, `Motion.resolved` and `cardShadow` exist. Remaining work: map the hard-coded radii onto `Radius` only after visual review.
2. Chat toolbar rule extracted to `ChatToolbarRules`, with tests.
3. Dynamic Type scaling for fixed chat icons: check with `@ScaledMetric` before claiming it is done.

Next step, from the plan: Lot A (Settings), one commit after build and visual check.

## Remaining work, by screen

Work one screen at a time. Each screen is one commit, after its build and visual check.

### Lot A: Settings (`AppSettingsView.swift`, 599 lines)
- Replace ad hoc section headers and captions with `Typography` roles.
- Use `Radius` and the shared shadow for grouped cards.
- Check that the settings window minimum width still fits the sidebar.
- Confirm Reduce Motion behaviour on toggles and disclosure groups.

### Lot B: Models (`ModelLibraryView.swift`, `ModelCenterView.swift` 744 lines, `Models/ModelCatalogRow.swift`)
- Unify row layout and status pills with `LocalMLXStatusPill` and `LocalMLXMetricBadge`.
- Keep download and delete confirmation behaviour unchanged.
- Verify that the model catalog detail sheet still opens from keyboard.

### Lot C: Discover
- Align the catalog presentation with Lot B.
- No change to the source or network behaviour.

### Lot D: Documents (`DocumentWorkspaceView.swift`, 596 lines)
- Restyle attachment and workspace cards.
- Keep extraction and vector-cache behaviour untouched.

### Lot E: Skills (`SkillsCenterView.swift`, 941 lines)
- Split the file into smaller views before restyling. Target: each file under 400 lines.
- Keep skill import and enablement logic unchanged.

### Lot F: Compare and Telemetry
- `ModelComparisonView.swift`, `TelemetryChartView.swift` (735 lines), `GenerationMetricsView.swift`.
- Charts need `AXChartDescriptor` for accessibility. This is still open from the earlier audit.

### Lot G: Conversation history and inspector
- `ConversationHistoryView.swift`, `ChatInspectorView.swift` (671 lines).
- Align list rows and section headers with the shared tokens.

### Lot H: Menu bar and secondary windows
- `MenuBarPopoverView.swift`. It has its own window lookup, duplicated from `MyApp.swift`. Move that lookup to one shared helper.
- Rename, assign project, and sheet presentations in `ContentView.swift`.

### Lot I: Accessibility and localization pass
- Dynamic Type on every screen.
- VoiceOver labels and hints on new elements.
- Every new user-visible string added in English, with a French translation in `Localizable.xcstrings` (`en` and `fr`, state `translated`).
- Update key and test counts in `README.md` and `Agent.md` when they change.

## Open items from the earlier audit

- Done: silent `try?` failures in `LocalConversationStore` and `LocalDocumentWorkspaceStore` are now logged through `StoreDiagnostics` (OSLog). Journal updates after the index commit stay non-throwing on purpose: a throw there would roll back committed imports. Covered by a corrupt vector-cache test.
- Remaining `.shared` singletons read from view bodies.
- Remaining fixed icon sizes outside the chat screen (`ModelLibraryView`, `SkillsCenterView`, `DocumentWorkspaceView`, `MenuBarPopoverView`).
- Missing tests: MCP injection with a fake client, and deep links and Handoff.
- Radii still hard-coded: 2, 5, 6, 7, 9, 10, 11, 16 pt. Map each to a token only when the visual result is reviewed.

## Validation for every lot

```bash
xcodebuild build -project "Local MLX.xcodeproj" -scheme "Local MLX" \
  -destination "platform=macOS" CODE_SIGNING_ALLOWED=NO

xcodebuild build -project "Local MLX.xcodeproj" -scheme "Local MLX" \
  -destination "generic/platform=iOS Simulator" CODE_SIGNING_ALLOWED=NO

xcodebuild test -project "Local MLX.xcodeproj" -scheme "Local MLX" \
  -destination "platform=macOS" CODE_SIGNING_ALLOWED=NO
```

Also check, on the working Mac:

- Light and dark appearance
- French locale with the largest Dynamic Type size
- VoiceOver on the screen's main action
- Keyboard shortcuts still fire (⌘N, ⌘K, ⌘1–7, ⌘I, ⌘L, ⇧⌘C, ⇧⌘T, ⇧⌘B, ⇧⌘M, ⇧⌘U, ⌘.)
- Window resized to the minimum width (920 × 620 pt on the main window)

## Risks

- Visual regressions cannot be detected without a rendered view. Each lot needs a screenshot review.
- Text selection, scroll position, and streaming updates in the transcript are easy to break during a layout change.
- Splitting `SkillsCenterView` changes the view identity. Check that selection and sheets still reset as before.
- The plan's line counts and commit references were out of date. Re-check them before starting each lot.

## Status after the implementation pass

Verified: macOS build, iOS Simulator build, macOS tests (all pass).

| Lot | Done | Not done (needs visual review or a decision) |
| --- | --- | --- |
| A Settings | Caption text uses `Typography.metadata`. Radii 8/12/14 use `Radius`. The monitor is injected, not read from `.shared` in `body`. | Section header restyle, card grouping, minimum-width check. Needs screenshots. |
| B Models | Fixed icon sizes converted to `@ScaledMetric`. Radii mapped. | Ad hoc pills not yet replaced with `LocalMLXStatusPill` / `LocalMLXMetricBadge`: this changes the look and needs review. |
| C Discover | Shares the Models code path, so the radii and icon changes apply. | No separate restyle. |
| D Documents | Radii mapped. | Card restyle to `localMLXSurface` not done: needs review. |
| E Skills | `SkillsCenterView` split: main 384 lines, `+List` 183, `+Detail` 206, `+Actions` 128, `SkillsCenterSheets` 293. Members are no longer `private`, because they cross files. | Logic unchanged; still needs a run-through of selection and sheets. |
| F Compare and Telemetry | `AXChartDescriptor` added to the decode-speed and benchmark-history charts. | Compare view not reviewed. |
| G History and inspector | Inspector reads `runtimeMonitor` instead of `.shared`. Icon sizes scaled. | Row and section alignment not changed. |
| H Menu bar | Duplicate window lookup moved to `MainWindowPresenter` (in `MyApp.swift`). | None. |
| I Accessibility and localization | `Tokens per second` added to the catalog with a French translation. | Deep-link and Handoff tests: no such code exists in this repository, so there is nothing to test. MCP fake-client tests: need a protocol around `LocalMCPClientService`, not done. Dynamic Type review on each screen: not done. |

Open items:
- Radii 2, 5, 6, 7, 9, 10, 11, 16 pt are still hard-coded. Each needs a visual check before it maps to a token.
- `.shared` defaults remain in `init` parameters. This is intentional; only reads in `body` were removed.
