# Chat and sidebar: work packages

Design record: `plans/directions/gauge-premium.md`. The foundation is committed; these packages apply it.

**Intent.** A calm reading page around two instruments. The bar is this device's memory. The ring is the room left in this conversation. Nothing else on the page is blue except the main action and what is switched on.

## Rules for the three agents
- Work only in `/Users/theo/Developer/worktrees/Local-MLX-2027`, branch `gauge-premium-tokens`. Quote paths: they contain spaces.
- Touch only the files of your package. You may create the new files it names, and split further if a file passes about 300 lines. New files join the target by themselves: never edit the Xcode project.
- You are free to polish spacing, order and small details inside your files. Keep every action, shortcut, `help`, accessibility label, condition and callback. When you move code, move its modifiers with it.
- No invented feature, number or text. Reuse existing strings. For a new one: write it in English in the code, **do not edit `Localizable.xcstrings`**, and report the key with its French translation.
- Do not edit the foundation: `Theme/`, `LocalMLXTheme.swift`, `Views/Gauge/`, `Views/Shared/`, `Models/`. If it blocks you, report it.
- No commit. Never touch `xcuserdata/`, `graphify-out/`, `.serena/cache/`, `.build/`, `DerivedData/`. `project.xcproj` shows as modified: Xcode re-sorted a key, leave it.
- Self-check: `mcp__xcode__XcodeRefreshCodeIssuesInFile` on each file you changed (workspace from `XcodeListWorkspaces`). The other agents are editing at the same time, so **do not run a full build**: errors in files that are not yours are expected. Never use `xcodebuild`.
- Report: files changed, new strings with French, anything you could not do, and that nothing was rendered.

## Foundation cheat sheet
| Need | Use |
| --- | --- |
| Surfaces | `LocalMLXTheme.Surface.canvas / .sidebar / .card / .well / .bubble / .selection / .hairline` |
| Text | `LocalMLXTheme.Ink.primary / .secondary / .tertiary` instead of `.primary / .secondary / .tertiary`. No `tertiary` on `selection` or `bubble` |
| Blue text or icon | `LocalMLXTheme.accent`; active background `accentWash` |
| White label | `.localMLXProminentButton()`, or the fills `accentFill`, `dangerFill`. Never white on `accent` |
| Meaning | `successTint`, `warningTint`, `dangerTint` instead of `.green`, `.orange`, `.red`; always with a symbol or words |
| Row button | `.buttonStyle(.gaugeRow(isSelected:))`: 32 pt Mac, 44 pt iOS, hover, focus shape |
| Icon button | `.buttonStyle(.gaugeIcon)` or `.gaugeIcon(isActive:)`, with a `Label(title, systemImage:)`. Already 44 pt on iOS: remove `localMLXTouchTarget()` |
| Chip in a strip | `.buttonStyle(.gaugeChip)` or `.gaugeChip(isActive:)` |
| Measures | `.font(LocalMLXTheme.Typography.readout)` |
| Spacing | `LocalMLXTheme.Spacing.xs 4 / sm 8 / md 12 / lg 16 / xl 24 / xxl 32 / xxxl 48` |
| Radius | `LocalMLXTheme.Radius.control 10 / card 16 / composer 26` |
| Motion | `withAnimation(LocalMLXTheme.Motion.resolved(.quick or .standard, reduceMotion: reduceMotion))` with `@Environment(\.accessibilityReduceMotion)`. Write `LocalMLXTheme.Motion.quick` in full. Never animate streamed text |
| Memory | `viewModel.memoryReading`, `MemoryGauge(scale: MemoryScale(reading), size: .line / .bar / .scale)`, `DeviceMemoryFooter`, `ContextMeterButton` |

---

## Package A: sidebar and iOS root
**Intent.** A quiet index. Titles do the work, icons only mark destinations and projects, the current chat is a neutral fill, and the foot is the memory bar.

**Files**
- Edit: `Local MLX/ContentView+Sidebar.swift`, `Local MLX/ContentView+ChatSidebar.swift`, `Local MLX/ContentView.swift` (state only, if needed), `Local MLX/Platforms/iOS/IOSRootView.swift`, `Local MLX/Views/Sidebar/SyncStatusButton.swift`
- Create in `Local MLX/Views/Sidebar/`: `SidebarSectionHeader.swift`, `SidebarChatRow.swift`, `SidebarProjectRow.swift`

**Order of the chat sidebar (no search)**
1. New Chat (`square.and.pencil`, hidden when compact as today), Models (`square.stack.3d.up`), History (string "History", `clock.arrow.circlepath`, action of today's "All History" row).
2. Pinned, if any. 3. Projects. 4. Recent chats by date. 5. "All History" row only when `lists.recents.count == SidebarChatLists.recentLimit`.

`Models` and `History` are `isSelected` when `coordinator.selectedSection` is `.models` / `.history`. A chat is selected only when the section is `.chat` or `nil` and it is the active one, so there is never more than one selected row.

**Changes**
1. `SidebarSectionHeader`, a list row, replaces `Section(isExpanded:)`:
```swift
struct SidebarSectionHeader: View {
    let title: LocalizedStringKey
    var isExpanded: Binding<Bool>?          // nil: a plain title
    var addTitle: LocalizedStringKey?       // "New Project"
    var onAdd: (() -> Void)?
}
```
   Title `.font(LocalMLXTheme.Typography.sectionLabel)`, `Ink.secondary`, `.isHeader`; 16 pt above, 4 pt below, 10 pt horizontally. When `isExpanded` is set, title and a small rotating chevron form one plain button with accessibility value "Expanded" / "Collapsed". `onAdd` shows a trailing `plus` in `.gaugeIcon` with `.help(addTitle)`. Projects uses it and the separate "New Project" row disappears, except when there is no project at all: then keep the row, so the section is not empty. Drop `sidebarGroupHeader` once unused; the settings list uses the new header too.
2. Recents: `ForEach(ConversationDateGroup.sections(for: lists.recents))`, one plain header per group (`section.group.title`), then its rows. No chats: the "No chats yet" placeholder under a "Recents" header.
3. `SidebarChatRow`: no leading icon. One title line, optional two-line snippet (`Typography.metadata`, `Ink.secondary`, 6 pt vertical padding), `.fontWeight(isSelected ? .medium : .regular)`. Trailing, one at a time: "…" menu on hover, else a mini `ProgressView` when this is the active chat and `chatViewModel.isGenerating` (accessibility label "Generating response"), else the conflict triangle in `warningTint` with its label. The "…" menu holds the context menu's content:
```swift
Button(action: onOpen) { label.padding(.trailing, isHovered ? 28 : 0) }
    .buttonStyle(.gaugeRow(isSelected: isSelected))
    .overlay(alignment: .trailing) {
        if isHovered {
            Menu { menu() } label: { Label("More Actions", systemImage: "ellipsis") }
                .menuStyle(.button).buttonStyle(.gaugeIcon).menuIndicator(.hidden)
                .fixedSize().help("More Actions").padding(.trailing, 2)
        }
    }
    .onHover { isHovered = $0 }
    .contextMenu { menu() }
```
   `menu` is a `@ViewBuilder` closure, and the menu itself stays in `ContentView+ChatSidebar` where the actions are. Keep both swipe actions (pin tint `warningFill`, not `.orange`) and `.isSelected`. In a project: 20 pt leading inset.
4. `SidebarProjectRow`: `square.stack` icon, name, rotating chevron, same hover menu as the chat row with the project's context menu content. Its "New Chat" child row stays, inset 20 pt, label "New Chat in Project".
5. Every row: `.listRowSeparator(.hidden)`, `.listRowBackground(Color.clear)`, `.listRowInsets(EdgeInsets(top: 1, leading: 0, bottom: 1, trailing: 0))` on Mac and iPad, leading and trailing 10 in the compact drawer. Remove `rowPadding`, `sidebarAction`'s plain style and `accentWash` selection: `.gaugeRow` replaces them. Keep `.listStyle(.sidebar)` and the system material; do not paint the Mac or iPad sidebar.
6. Footer (`sidebarFooter`): hairline on top, then `DeviceMemoryFooter`, then a row with Settings (`.gaugeRow()`) and `SyncStatusButton` when sync is on. 8 pt around.
```swift
DeviceMemoryFooter(
    viewModel: chatViewModel,
    settings: coordinator.generationSettings.settings,
    onOpenRuntimeSettings: { openSettings(.category(.performance)) }
)
```
   The settings sidebar has no footer today; leave it so.
7. Settings sidebar rows: `.gaugeRow(isSelected:)`, monochrome icon, no white on blue. "Chat" back row: `.gaugeRow()`.
8. `SyncStatusButton`: `.gaugeIcon`; the error symbol keeps `warningTint`. Keep help, label, value.
9. iPhone drawer (`IOSRootView`): background `Surface.sidebar` for the drawer (canvas stays for the main screen); hairline then `DeviceMemoryFooter` between the list and `drawerBar`, its action closing the drawer first (`setDrawer(false)`), then `settingsCategory = .performance` and `selectedSection = .settings`. New Chat: add `.tint(LocalMLXTheme.accentFill)` after `.glassProminent`. The dimming over the main screen goes from 0.04 to 0.12, and the drawer title uses `.title2.weight(.bold)`. Keep the drag gestures, the 16 pt edge, the accessibility labels and the settings sheet as they are.
10. `#Preview`s: header variants; a chat row in each state (normal, selected, generating, conflict, snippet, inset); a project row. 252 pt wide, on `Surface.sidebar`. Build a `ConversationSummary` from a `LocalConversation`, as `ChatView`'s previews do.

**Do not break:** full-text search and its two placeholders, search replacing the sections, projects kept by name, delete confirmations, rename, pin, move, conflict resolution, disabled New Chat while loading, `expandedProjects`, iPhone back to `.chat` from settings, `syncSettingsPath`.

**Check:** no `Color.white`, `.orange` or `accentWash` left in your files; `ContentView+ChatSidebar.swift` under 300 lines; every callback of the old rows has a caller.

---

## Package B: composer, model menu, readout strip
**Intent.** One solid card you write in, resting on a thin strip that reads out the state of the conversation. Text never overlaps the transcript.

**Files**
- Edit in `Local MLX/Views/Chat/`: `ChatView+Composer.swift`, `ChatScreen.swift`, `ChatComposerCard.swift`, `ChatComposerCard+Actions.swift`, `ChatComposerCard+AddMenu.swift`, `ChatComposerContextBar.swift`, `ComposerModelMenu.swift`, `ChatWebSearchButton.swift`, `ChatMCPViews.swift`, `SlashSuggestionsList.swift`, `AttachmentThumbnailView.swift`
- Create in the same folder: `ComposerPrimaryButtonStyle.swift`, `ComposerAttachmentChip.swift`

**Changes**
1. `ChatComposerCard` gets a third view builder, `footer: () -> Footer = { EmptyView() }`, for the strip. Structure, replacing the glass, the shadow and the overlay:
```swift
VStack(spacing: 0) {
    card                                    // today's content, 16 pt horizontal, 12 pt vertical
        .background(LocalMLXTheme.Surface.card, in: shape)
        .overlay { shape.strokeBorder(borderColor, lineWidth: 1) }
    footer
}
.background {
    shape.fill(LocalMLXTheme.Surface.well)
        .strokeBorder(LocalMLXTheme.hairline, lineWidth: 1)
        .shadow(color: LocalMLXTheme.cardShadow, radius: 16, y: 6)
}
// shape: RoundedRectangle(cornerRadius: ChatStyle.composerCornerRadius, style: .continuous)
```
   `borderColor` is `accentOutline` when the field has focus, else `hairline`. The dashed accent border while a file is dragged stays. This is the only shadow of the page. The slash suggestions stay outside and above.
2. `ChatComposerContextBar` becomes that footer: no capsule, no material. `HStack(spacing: 4)`: a horizontal `ScrollView` with the items (hidden indicators), then, outside it, `ContextMeterButton(viewModel:settings:onOpenRuntimeSettings:)`. Height `Metrics.readoutHeight`, 8 pt horizontal padding. It shows when it has an item or `ContextMeterButton.isNeeded(viewModel:)`: extract today's long condition into a private `hasItems`.
   - Items that act (skills, memory, instructions, workspace) are `.gaugeChip(isActive:)`. Notices (private chat, web, image text, reading documents) are plain labels in `Typography.metadata` and `Ink.secondary`; Private Chat keeps the accent.
   - Remove the "Last prompt: N tokens" label: the meter replaces it. Leave its string in the catalog.
   - While generating, show `liveTokensPerSecond` ("… tok/s", `Typography.readout`) just before the meter in regular width, and remove it from `ComposerModelMenu` with its parameter.
3. Composer width: `.frame(maxWidth: ChatStyle.columnWidth + 32)`, so its text lines up with the reading column. Outer padding 16 pt, 12 pt when compact.
4. Behind the whole panel, only when `viewModel.hasMessages`, so that the transcript fades out before the strip:
```swift
.background {
    LinearGradient(
        stops: [.init(color: LocalMLXTheme.canvasBackground.opacity(0), location: 0),
                .init(color: LocalMLXTheme.canvasBackground, location: 0.35)],
        startPoint: .top, endPoint: .bottom
    )
    .ignoresSafeArea(edges: .bottom)
    .allowsHitTesting(false)
}
```
5. Row: `+`, web, tools, spacer, model, mic, primary. The first three and mic use `.gaugeIcon(isActive:)`. Web keeps the word "Web" when on in regular width, and tools keep their count and "Configure": there use `.gaugeChip(isActive:)` with icon and text. The `+` menu: `.menuStyle(.button).buttonStyle(.gaugeIcon)`. Dictating: `waveform` symbol, active state, same labels and values.
6. `ComposerPrimaryButtonStyle(kind: .send / .stop)`: a 34 pt circle on Mac, 36 pt in a 44 pt target on iOS, scaled with text and capped at 52 like `iconButtonSize`. Send and voice: `accentFill`, white symbol, `accentPressed` when pressed. Stop: `Ink.primary` fill, `canvasBackground` symbol. Disabled: `GaugeColor.track` fill, `Ink.secondary` symbol. Keep Command-Return, `isStopJustReplaced`, labels, hints and help. Use `.contentTransition(.symbolEffect(.replace))` between states, off with Reduce Motion.
7. `ComposerModelMenu`: a quiet pill, no fill at rest and `Surface.well` on hover, family icon, name, chevron. Keep the loaded dot (`successTint`) with `.help("Loaded")`, the loading spinner, the icon-only accessibility size, the Apple model row with its reason, and all menu items.
8. `ComposerAttachmentChip`, moved out of the card: `Surface.well`, 10 pt radius, 28 pt thumbnail for images, name, `warningTint` triangle, remove button with its 44 pt area. No glass.
9. `SlashSuggestionsList`: `Surface.card`, hairline, 16 pt radius, no glass. Highlighted row `Surface.selection`, its icon in `accent`. Keep the scrolling and the 220 pt maximum.
10. `ChatMCPApprovalCard`: `Surface.card`, hairline, `warningTint` symbol; tool name first, then server, then arguments in a `Surface.well` box with 10 pt radius. Text at least `.caption`, never `.caption2`. Keep the unverified-claims sentence word for word.
11. `ChatView+Composer.swift`: feedback banner animation through `Motion.resolved`. `ChatScreen`: keep the single `GeometryReader` and its comment; you may tune the 0.3 lift for the taller panel.
12. `#Preview`s: empty, with text, generating, two attachments, slash list, approval card, each also in dark. Use `LocalChatViewModel(previewModel:messages:)` for the strip.

**Frozen signatures** (package C owns them): `ChatFeedbackBannerView`, `ChatSuggestionChips`. Call them exactly as today.

**Do not break:** Return, Command-Return, Up in an empty field, arrows, Tab and Escape in the suggestions, Escape to stop or cancel an edit, drop, paste, camera, scan, transcription, workspace and photo sheets, web consent alert, MCP unavailability popover, memory popover, focus triggers, `onActivity`.

**Check:** no `localMLXGlass`, `localMLXFloatingGlass`, `.regularMaterial`, `.orange` or `.red` left in your files; each parameter of `ChatComposerCard` is still used; `ChatComposerCard.swift` is shorter than today's 511 lines.

---

## Package C: transcript, messages, states
**Intent.** Read first. A reply is text on the page: no bubble, no box around secondary parts, measures and actions on one quiet line.

**Files**
- Edit in `Local MLX/Views/`: `ChatView.swift`, `ChatTranscriptView.swift`, `MarkdownMessageView.swift`, `GenerationMetricsView.swift`, `ResponseSpeechPlaybackControls.swift` (the view at the end only)
- Edit in `Local MLX/Views/Chat/`: `ChatView+Transcript.swift`, `ChatMessageRow.swift`, `ChatStatusBanners.swift`, `ChatSupportViews.swift`, `ChatModelChoiceCard.swift`, `ChatFollowUp.swift`, `ChatWebSourcesView.swift`, `ChatFindBar.swift`
- Create in `Local MLX/Views/Chat/Message/`: `ChatMessageDisclosure.swift`, `ChatMessageActions.swift`, `ChatMessageSources.swift`, `ChatReplyStatus.swift`
- Create in `Local MLX/Views/Chat/Markdown/`: `MarkdownCodeBlockView.swift`, `MarkdownTableView.swift`
- Create `Local MLX/Views/Chat/ChatStatePreviews.swift`

**Changes**
1. Split `ChatMessageRow` (583 lines): the row keeps layout, `Equatable`, hover, find highlight, context menu and exporter. Disclosures, actions and sources move out. Any new property the row draws must be added to `==`.
2. User message: `Surface.bubble`, 16 pt radius, `Ink.primary`, `ChatStyle.userBubbleMaxWidth`. The edit button and double-click stay.
3. Reply: `.body`, line spacing 5, `Ink.primary`, 12 pt between blocks, 32 pt between messages (24 when compact). Model name above it only when it differs from the previous reply's: add `showsModelName: Bool`, computed in the transcript's single pass (`promptReplies`), and put it in `==`. When it is hidden, keep "Model: …" as an accessibility label on the reply's container.
4. `ChatMessageDisclosure(title:symbol:detail:isExpanded:content:)`: a one-line plain button (symbol, title, detail in `Typography.readout`, chevron) in `Ink.secondary`; open, the content sits behind a 2 pt `hairline` rule on the leading edge with 12 pt of space. No box. Used by reasoning, tool cards, document sources and web sources.
   - Reasoning: collapsed from the start, also while thinking; opening it is up to the reader, and it then stays as they left it. Title "Thinking…" with a `.symbolEffect(.pulse)` (off with Reduce Motion), then "Reasoning" with the detail "%lld tokens" when `generationMetrics?.reasoningTokenCount` is above 0. Remove the automatic opening code. There is no measured thinking duration: do not show one.
   - Web sources: the searched words stay visible when folded.
5. `ChatReplyStatus`: one line before the first token: small `ProgressView` and the existing texts ("Generating response", "Searching the web…", "Summarizing earlier messages…"). Remove the blue bar at the top of `ChatView` and pass `viewModel.prefillProgress` down instead: when set, the text is "Prefilling prompt" with the percentage in `Typography.readout`. Pass nil when not generating, and round it to whole percents before the comparison so the row does not redraw for nothing.
6. Actions and measures on one line under the reply: actions left in `.gaugeIcon`, 2 pt apart, first icon aligned with the text; measures right. When it does not fit, measures go below (`ViewThatFits`). On Mac the line shows for the latest reply, on hover, or with several versions, and keeps its height when hidden, as today. When hidden, use `opacity(0)` rather than removing the buttons if that keeps keyboard access simple.
   `GenerationMetricsView` becomes "212 tok · 4.8 s · 44.1 tok/s" in `Typography.readout`, `Ink.tertiary`, a plain button opening the same details in a popover (`.presentationCompactAdaptation(.popover)`) instead of pushing the page. Keep all rows and conditions.
7. Code block: `Surface.well`, 16 pt radius, no border; header with the language and Copy as text and icon, 1 pt hairline under it; Preview when supported. Keep line numbers from three lines (`Ink.tertiary`), left-to-right, deferred highlighting and `Equatable`. Copy needs `localMLXTouchTarget()` on iOS. `lines` is computed several times: compute it once in `body`.
   Table: hairlines only, header in semibold on `Surface.well`, no zebra. Quote: 3 pt `GaugeColor.outline` rule, no fill, no blue. Math block: `Surface.well`, no border. Text at least `.caption`.
   `MarkdownMessageView` keeps its initializer: Compare and the model page use it.
8. States:
   - `ChatHomeHero`: avatar 72 pt, no blur, greeting in `Typography.heroTitle` (`.title.weight(.semibold)` when compact), existing subtitle, `Ink` colours. Private chat keeps its text.
   - `ChatSuggestionChips` (signature frozen): capsules on `Surface.card` with a hairline, hover through `Surface.selection`, 44 pt on iOS.
   - `ChatModelChoiceCard`: the memory of the device is the focal point, above the choices: "Device Memory", its size in `.title.weight(.semibold).monospacedDigit()`, a `MemoryGauge(size: .scale)` and `MemoryLegend`. Each recommendation gets a line gauge drawn as an estimate:
```swift
let reading = MemoryReading(
    snapshot: MLXMemorySnapshot(activeBytes: 0, cacheBytes: 0, peakBytes: 0,
        recommendedMaxBytes: MLXDeviceGate.maxRecommendedWorkingSetBytes(), modelBytes: nil),
    isModelLoaded: false
)
// The app counts loaded weights as 1.2 times their size on disk (ModelLoadingGuardrail).
MemoryScale(estimatedBytes: Int64(recommendation.approximateGigabytes * 1_000_000_000 * 1.2),
            physicalBytes: reading.physicalBytes, limitBytes: reading.limitBytes)
```
     Build `reading` once in a stored property, not in `body`. Keep the Apple model first when available, the highlighted warning, the reasons, the menu of installed models and `ViewThatFits`. Maximum width 380.
   - `ChatModelLoadingBanner`: name, step and Cancel as today, plus a thin row of steps (preparing, reading, warming up, restoring): four 4 pt capsules, `accent` up to the current one, `GaugeColor.track` after, hidden from VoiceOver. No percentage: none is measured.
   - Banners: one stack, 8 pt apart, `ChatStyle.columnWidth`, `Surface.card` with a hairline, tint only on the symbol. `ChatFeedbackBannerView` (signature frozen): same look, 16 pt radius, `warningTint` for warnings.
   - `ChatFindBar`: `Surface.card`, hairline, `.gaugeIcon` for the arrows; keep all shortcuts and announcements.
   - `ChatFollowUpBar`: `.gaugeChip` with a hairline capsule.
   - Jump button: `.help`, label and 44 pt target on iOS; its scroll must follow Reduce Motion, which it does not today.
9. `ChatStatePreviews.swift`, sample data only, 920 × 640 and 390 × 760, light and dark: a long reply with heading, list, code, table and quote; a reply with reasoning and web sources; thinking; loading; model load error; missing model; empty; no model. The existing previews of `ChatView` stay.

**Do not break:** message ids and scroll anchors, bottom anchoring while streaming, `TranscriptRowActions`, the `Equatable` rows, incremental Markdown parsing, find, versions, continue, branch, quote, remember, try with, PDF and Word export, report, share, read aloud, VoiceOver announcements, alerts and sheets in `ChatView`.

**Check:** no `LocalMLXTheme.surface`, `.subtleFill`, `.orange` or `.caption2` left in your files; `ChatMessageRow.swift` under 300 lines; every item of the old action bar, "…" menu and context menu still has a caller.

---

## After the three packages (coordinator)
1. Add the reported strings to `Localizable.xcstrings` in the eight languages of the catalog (compact JSON round-trips with `indent=2, separators=(',', ' : ')` and a final newline).
2. `BuildProject` for My Mac with `buildForTesting`, then for an iPhone simulator. Filter `GetBuildLog` with `**/Local-MLX-2027/**`: an unfiltered iOS log is full of warnings from mlx-swift.
3. `RunAllTests`. Reference before the packages: 479 passed, 0 failed, 4 not run (MCP tests that start a process).
4. Render light, dark, compact and French. Images from a test cannot be read from the app's container: use `Attachment.record(data, named:)` and `xcrun xcresulttool export attachments`. `ImageRenderer` does not draw `List` or `ScrollView`: use the simulator or the Mac app for whole screens. The simulator has no Metal, so its memory bar stays empty: judge that one on the Mac or in the previews.
5. Review with `reviewer`, one commit per package, then ask the author before any push.

## Second wave, in order
Same foundation, one package each. D and E can run in parallel, then F and G, then H.

| Package | Screens | Intent |
| --- | --- | --- |
| D Models | `ModelCenterView`, `ModelLibraryView`, `Views/Models/*` | The device's bar once at the top. A line gauge on each row, outlined until the model has run. `FitVerdictLabel`: symbol and words, no pill. Redacted rows while loading. Verdict logic unchanged. |
| E Settings | `Views/Settings/*`, `GenerationSettingsView`, `LocalAPIServerSettingsView` | Grouped cards on `Surface.sidebar`, monochrome icons. Runtime opens on the 22 pt gauge and its legend; the system `Gauge` in `RuntimeStatusSections` goes. |
| F First launch | `Views/Onboarding/*`, `ModelSetupWizardView` | The device's memory as the opening image, same block as the no-model state of the chat. Five steps and Skip unchanged. |
| G Compare and history | `ModelComparisonView`, `Views/Compare/*`, `ConversationHistoryView`, `Views/History/*`, `ChatInspectorView*` | Two reading columns with one measure line each. History rows like the sidebar's. The inspector starts with the memory panel's content. |
| H Around the app | `Views/MenuBar/*`, `CommandPaletteView`, `QuickAsk`, `LocalMLXWidgets/*` | The same bar everywhere. The widgets need the palette and the gauge in `LocalMLXShared`, and memory values in the widget snapshot: move them first, in their own commit. |

Not included without the author's approval: a page per project, a measured speed per model, chats dragged onto projects.
