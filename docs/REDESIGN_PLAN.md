# Interface Redesign Plan

Status: not started on the current `main`. Nothing in this plan has been compiled or visually reviewed. Every step must pass a macOS and iOS build, and a visual review on device, before the next step starts.

Verified against the repository on `main` (6 commits, no other branch, working tree clean apart from `xcschememanagement.plist`).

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

## Corrections to the previous version

The earlier "Done so far" list did not match the repository:

- Commits `bd8c76a`, `04b2436`, `ced2e78`, `60462f5` do not exist. Items 1 to 4 and 7 are not in the history.
- Items 5 and 6 are described as uncommitted, but the working tree has no such changes.
- `LocalMLXTheme` has no `Radius`, `Typography`, `Motion`, or `cardShadow` tokens. It exposes `compactCornerRadius` (10), `mediumCornerRadius` (14), `cardCornerRadius` (18), and `localMLXSurface(cornerRadius:)`.
- No `ChatToolbarRules`, `ChatStyle.columnWidth`, or `@ScaledMetric` usage exists in the code.
- The chat split is only partial. `Views/Chat/ChatHeaderView.swift`, `Views/Chat/ChatSupportViews.swift`, `Views/ChatComposerView.swift`, and `Views/ChatTranscriptView.swift` exist. `ChatScreen`, `ChatMessageRow`, `ChatComposerCard`, `ChatStatusBanners`, `ChatToolbarContent` and `ChatView+SlashCommands` do not.

Start the next session from this verified state, not from the earlier list.

## Foundations to build first

1. Add the missing tokens to `LocalMLXTheme`: `Radius` (small, medium, large), `Typography` roles, `Motion.resolved` (disabled when Reduce Motion is on), and a shared card shadow. Map the existing `compactCornerRadius`, `mediumCornerRadius`, and `cardCornerRadius` onto them rather than duplicating values. Keep the values unchanged in this step.
2. Extract the chat toolbar rule into a testable type with Swift Testing tests (`@Test`, `#expect`).
3. Add `@ScaledMetric` to the fixed chat icons.

Each foundation step is one commit after build and tests pass.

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

- `try?` writes in `Services/LocalConversationStore.swift`: lines 453, 488-500, 580, 590 (journal writes).
- `try?` writes in `Services/LocalDocumentWorkspaceStore.swift`: lines 175, 637-653 (vector-cache reads and writes).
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
