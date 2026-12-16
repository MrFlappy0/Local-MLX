# Local MLX — Engineering Audit, Architecture & Validation Ledger

**Baseline Commit**: `8c59a79` (`main`)
**Environment**: Apple M5 Pro (24 GB Unified Memory), macOS 27.2.1 (`26B131`), Xcode 27.2 (`27B52`), Swift 6.4.2
**Key Dependencies**: `mlx-swift` `0.33.1`, `mlx-swift-lm` `3.33.0`, `swift-huggingface` `1.0.2`, `swift-jinja` `3.4.0`, `EventSource` `1.6.1`

---

## 1. Confirmed Defects & Security Hardening (P0–P1)

| Component | Severity | Root Cause & Fix Implemented |
|---|---|---|
| `LocalChatEngine.swift` | P1 | **Cross-chunk stop sequences**: Added stateful `StopSequenceFilter` holding back partial stop-sequence prefixes across chunks, selecting earliest match, and flushing safe tails on natural stream completion. |
| `LocalChatEngine.swift` | P1 | **Actor reentrancy & KV cache integrity**: Added `.resetting` / `.externalGenerating` guards before `await ...fork(...)`, tracked `isSessionCacheDirty` + `ChatSession.synchronize()` on stop/cancellation/error, stopped re-inserting mutated `priorExactEntry` in external session cache, and emitted `LocalGenerationFinishReason` + `LocalExternalCompletionEvent` token usage. |
| `LocalAPIServer.swift` & `LocalAPIModels.swift` | P0/P1 | **Streaming error masking & HTTP hardening**: Replaced `[DONE]` on stream failure with SSE `{"error":...}` events, added `NWConnection` disconnect cancellation, fixed single-chunk >16 KB header bypass (`431`), added constant-time Bearer token validation (`constantTimeEquals`), 15s request read timeout (`408`), honest JSON-mode validation (`502` on invalid JSON), `LocalAPIUsage` reporting, and authenticated `GET /v1/health`. |
| `LocalMCPClientService.swift` | P0/P1 | **HTTP redirect & stdio lifecycle**: Blocked `3xx` redirects off loopback via `LoopbackNoRedirectDelegate`, added 2 MB response cap, `Mcp-Session-Id` & `MCP-Protocol-Version: 2025-03-26`, SSE response extraction, concurrent `stderr` draining, `Task` cancellation cleanup, `SIGKILL` fallback, and removed dead `runStdioJSONRPC`. |
| `ArtifactPreviewSheet.swift` | P0 | **Offline CSP & SVG/Mermaid isolation**: Injected strict CSP into `<head ...>`, `<html>` without `<head>`, and fragments; stripped `<meta http-equiv="refresh">`; enforced `script-src 'none'` + script stripping + `allowsContentJavaScript = false` on SVG previews; HTML-escaped Mermaid labels; restricted `WKWebView` navigation strictly to `about:blank`. |
| `LocalChatViewModel.swift` | P1 | **State & MCP approval lifecycle**: Scoped `PendingMCPToolApproval` to `conversationID`, added rollback + guard to `selectMessageVersion`, cleared pending approvals on resets/branches, executed auto-approved MCP tools inline without premature `finishGeneration()`, removed dead pre-coalescer buffers, and wired `streamExternalCompletionEvents` in `AppCoordinator.swift`. |

---

## 2. MLX Performance Engine & Swift Charts Dashboard

- **Dynamic Hardware Detection (`AppleSiliconHardware.swift`)**: Added Metal `MTLCreateSystemDefaultDevice()` working-set size, device name, Apple GPU family 9 check, P-core count (`hw.perflevel0.physicalcpu`), `AppleDeviceFormFactor` (`.mac`, `.iPad`, `.iPhone`, `.other`), and safe tier-based fallbacks for future unknown Apple Silicon processors.
- **Five Adaptive Profiles (`GenerationSettings.swift`, `SlashCommand.swift`)**: Added `.automatic` (resolves dynamically from RAM, `thermalState`, and `isLowPowerModeEnabled`) and `.energyEfficient` alongside `.balanced`, `.maxPerformance`, and `.lowMemory`.
- **Reproducible Benchmark Suite (`LocalChatEngine.swift`, `BenchmarkHistoryStore.swift`)**: Added `BenchmarkSuiteSummary` (median vs. peak throughput, cold/warm tracking, thermal label) and `runBenchmarkSuite`, plus backward-compatible `BenchmarkHistoryEntry` JSON/CSV export.
- **Swift Charts Dashboard (`TelemetryChartView.swift`, `ChatInspectorView.swift`)**: Upgraded live telemetry with avg/peak decode badges, Measured vs. Estimated tags, TTFT/prefill/load/gen stats, thermal indicator, and `PerformanceDashboardSheet` with `BarMark` historical comparisons and `.fileExporter` JSON/CSV export.

---

## 3. Hugging Face Model Center, MCP, iCloud Sync & English-First Transition

- **Reliable Download Progress (`ModelCatalogModels.swift`, `ModelCenterService.swift`, `ModelCenterViewModel.swift`, `ModelCatalogRow.swift`, `ModelCatalogDetailSheet.swift`)**: Implemented `ModelDownloadStage` and `ModelDownloadProgressTracker` with file-count vs. byte detection, monotonic progress clamping (97% max until verification/finalization), honest indeterminate states, speed/ETA, and curated discovery sections (*All Models*, *Recommended*, *Best for Coding*, *Reasoning*, *Lightweight*, *High Performance*).
- **MCP Center & Local API DX**: Expanded `LocalMCPServerPreset` with `sqliteLocal`, permission scopes, summaries, and platform checks; fixed `LocalAPIServerSettingsView` snippet `modelID` (`server.currentModel?.id`) and added `cURL` preset.
- **iCloud Sync Foundation (`iCloudConversationSyncService.swift`, `CustomPromptLibraryStore.swift`)**: Added versioned timestamped tombstones (backward-compatible with legacy `[UUID]`), non-destructive `syncCustomPrompts`, and retry-with-backoff `coordinatedWriteWithRetry`.
- **English-First Transition**: Switched default `interfaceLanguage` to `"en"` in `MyApp.swift` and `AppSettingsView.swift`, updated `AGENTS.md` and `Agent.md`, rewrote `README.md`, and upgraded `website/` (`index.html`, `docs.html`, `privacy.html`, `app.js`) to English-first with accurate metrics.

---

## 4. Phase 2 Engineering, UI, MCP, iCloud, Localization & Toolchain Validation

### Toolchain Verification Matrix
| Tool / Integration | Version / Status | Verification Result |
|---|---|---|
| Global & Repo Rules | `GEMINI.md` / `AGENTS.md` / `Agent.md` | Verified active; aligned `.agents/skills/local-mlx-interface-design/SKILL.md` with English-first (`interfaceLanguage = "en"`). |
| On-Demand Skills | `swiftui-pro`, `swift-concurrency-pro`, `swift-testing-pro`, `macos-swiftui-patterns`, `graphify`, `local-mlx-*` | Loaded via `read_file`; note symlinked `.codex` skills are readable by `read_file` even when hidden from sandboxed shell `test -e`. |
| Serena MCP | Active (`swift` LSP) | `find_symbol` and `get_symbols_overview` succeeded; `find_referencing_symbols` returned `[]` for Swift (`.xcodeproj` lacks `buildServer.json`). |
| Graphify | `0.9.130` (local AST-only) | Built `graphify-out/graph.json` across 119 code files: **2,554 nodes, 6,251 edges, 135 communities, 0 LLM tokens, 0 import cycles**. |
| RTK | `1.3.0` | `PreToolUse` hook active. `rtk gain` requires `BypassSandbox: true` (`history.db` outside workspace sandbox). **Before**: 114 cmds, 34.9K -> 22.8K (12.1K saved, 34.7%). **After**: 143 cmds, 37.2K -> 25.0K (12.3K saved, 33.1%, 4 oversized outputs excluded). |
| Sosumi MCP | Active | Verified `searchAppleDocumentation` (`MTLDevice.recommendedMaxWorkingSetSize`). |
| SwiftLint | CLI | Read-only lint on `Local MLX`: 401 diagnostics (no auto-fix run). |
| SwiftFormat | CLI | Dry-run `--lint` on `Local MLX` + `Local MLXTests`: 76/91 files unformatted (no auto-fix run). |
| Periphery | CLI | Blocked by Xcode 27.2 `.xcproj` format (`The project doesn't contain a .pbxproj file`). |
| Xcode MCP | Active (`workspace-eBqqoo45hW`) | Verified `XcodeListRunDestinations`, `GetTargetBuildSettings`, `RunAllTests`, `BuildProject`, `RunProject`, `StopProject`, `GetConsoleOutput`, `RenderPreview`. |

### Key Phase 2 Additions & Defect Fixes
- **iCloud Timestamp Preservation Fix (`LocalConversationStore.swift`, `iCloudConversationSyncService.swift`)**: Added `preserveTimestamp: Bool = false` to `LocalConversationStore.save(_:preserveTimestamp:)` and passed `preserveTimestamp: true` during iCloud sync import so remote `updatedAt` timestamps are preserved during multi-device conflict resolution.
- **Model-Aware Wired Memory & Hot-Loop Cleanup (`LocalChatEngine.swift`, `AppleSiliconHardware.swift`)**: Added `loadedModelBytes`-aware Metal wired-memory capping, per-turn `Memory.peakMemory = 0` reset in `generate(...)`, `generatedText` capacity preallocation, zero-overhead `stopSequences.isEmpty` fast path, and differentiated `.energyEfficient` vs `.lowMemory` budgets.
- **Honest Download Progress (`ModelCatalogModels.swift`, `ModelCatalogRow.swift`, `ModelCatalogDetailSheet.swift`)**: Removed `0.97` / `0.98` / `0.99` percentage caps; `.downloading` reports real `fractionCompleted`, while `.verifying` and `.finalizing` render as explicit indeterminate stages before `.completed` (`1.0`).
- **Categorized Settings, MCP Center & iCloud Preferences (`AppSettingsView.swift`, `LocalMCPClientService.swift`, `iCloudConversationSyncService.swift`)**: Redesigned Settings into 6 categories (`General`, `Performance`, `Models & Storage`, `iCloud Sync`, `MCP & Tools`, `Privacy & About`), added `appleDocsLocal` preset + `requirementsSummary`/`privacyNote`/`platformBadge`, per-server connection test status, `iCloudSyncedPreferences` (`schemaVersion = 1`), and English-first cleanup (`LocalMLXAppIntents.swift`).
- **Visual Previews & Website Showcase (`website/index.html`, `website/styles.css`, `README.md`)**: Added self-contained `#Preview` blocks, captured 4 macOS `RenderPreview` screenshots (`preview-telemetry.png`, `preview-settings.png`, `preview-model-catalog.png`, `preview-onboarding.png`), fixed iOS `#Preview` width clipping caught during `iPhone 18 Pro` preview inspection, and embedded the screenshots + SVG architecture diagram in `website/` and `README.md`.

---

## 5. Verified Build & Test Results

| Check | Tool / Command | Observed Result |
|---|---|---|
| macOS Unit Tests (Debug) | Xcode MCP `RunAllTests` (`Local MLX`, `My Mac`) | **89 passed, 0 failed, 0 skipped** (13 Swift Testing suites) |
| macOS Build | Xcode MCP `BuildProject` (`Local MLX`, `My Mac`) | **Build Succeeded** (0 errors, 111.2s) |
| iOS Simulator Build | Xcode MCP `BuildProject` (`Local MLX` + `LocalMLXWidgets`, `iPhone 18 Pro`, iOS 27.2 Simulator) | **Build Succeeded** (0 errors, 118.6s) |
| SwiftUI Previews | Xcode MCP `RenderPreview` (`AppSettingsView`, `TelemetryChartView`, `FirstLaunchPresentationView`, `ModelCatalogRow`) | **4 macOS PNGs rendered & inspected** (plus `iPhone 18 Pro` `AppSettingsView` layout check) |
| App Launch | Xcode MCP `RunProject` + `GetConsoleOutput` (`My Mac`, PID 80229) | **Launched cleanly**, stopped via `StopProject` |
| Patch Whitespace Check | `git diff --check` | Exit code **0** |

### Explicitly Unexecuted / Hardware-Dependent Checks
- `screencapture` of the live window failed (`could not create image from window` due to missing Screen Recording TCC permission / secondary-display bounds); SwiftUI visuals were verified via Xcode MCP `RenderPreview` instead.
- Physical iPhone/iPad runtime behavior, Live Activities on hardware, and live signed multi-device iCloud Drive container sync require physical devices with signed Apple Developer entitlements.

---

## 6. Phase 3: Targeted Final Validation

### Verified Improvements & Root-Cause Findings
1. **Serena Swift Reference Indexing**: Confirmed `find_referencing_symbols` returns `{}`; `xcode-build-server` is not installed and Xcode 27.2 uses `.xcproj` (no `.pbxproj`), so standalone `sourcekit-lsp` lacks per-file compiler flags (`-module-name`, SwiftPM `-I` paths) needed to resolve USRs against the index store. Compatible workflow without modifying the build architecture: `graphify-out/graph.json`, Xcode MCP `XcodeGrep`, and Periphery `--generic-project-config` against DerivedData `Index.noindex/DataStore`.
2. **Startup Layout & Glass Diagnostics (`LocalMLXTheme.swift`, `ContentView.swift`)**: Simplified `LocalMLXGlassModifier` (`content.glassEffect(baseGlass, in: shape)`) and refactored `ContentView.appSidebar` from `VStack` wrapping `List` to `List` with `.safeAreaInset(edge: .bottom)`. Captured a 75-frame `lldb` backtrace on `_NSDetectedLayoutRecursion` confirming all frames originate inside macOS 27.2.1 (`26B131`) AppKit (`FBSScene` -> `NSStatusItemVariantSceneDelegate` -> `NSSceneStatusItem._setupVariantScene:` -> `NSStatusItem._setDisplayIdentifier:`) for `MenuBarExtra`, with zero Local MLX frames in the stack.
3. **App Group `CFPrefsPlistSource` Warning (`LocalMLXWidgetSnapshot.swift`)**: Verified `Local MLX.entitlements`, `LocalMLXWidgets.entitlements`, and `REGISTER_APP_GROUPS = YES` match on `group.com.theonoel.LocalMLX`. Added a `FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:)` guard before calling `UserDefaults(suiteName:)` without altering production entitlements. Because `containerURL` resolves non-nil while macOS `cfprefsd` expects `$(TeamIdentifierPrefix)` on macOS App Group suite names, `cfprefsd` logs the detachment warning without crashing or corrupting user data.
4. **High-Signal SwiftLint Fixes (`LocalAPIServer.swift`, `LocalMCPClientService.swift`, `LocalAPIServerTests.swift`)**: Removed UTF-8 `String(decoding:)` round-trips in `LocalAPIServer` SSE streaming hot paths (direct `Data` framing), enforced strict `String(bytes: headerData, encoding: .utf8)` validation returning `400 Bad Request` on invalid UTF-8 HTTP headers (covered by new test `invalidUTF8HTTPHeadersReturnBadRequest`), and simplified `LocalMCPClientService` SSE line loop with `where`.
5. **Periphery Alternative on Xcode 27.2**: Verified `periphery scan` (`3.8.0`) works cleanly with `--generic-project-config` + `--skip-build` against DerivedData `Index.noindex/DataStore` without downgrading Xcode or converting `.xcproj`: reported 51 findings (42 `unused`, 9 `assignOnlyProperty`, including expected SwiftUI/AppIntents/delegate false positives and unused helpers like `LocalMLXGlassContainer`).
6. **UI & Accessibility Inspection (`ChatView.swift`, `ChatTranscriptView.swift`, `ModelCenterView.swift`, `TelemetryChartView.swift`, `DebugPerformanceBanner.swift`, `ModelCatalogRow.swift`, `Localizable.xcstrings`)**: Added self-contained `#Preview` blocks for `ChatView` (`Main Chat`) and `ModelCenterView` (`Model Catalog`), rendered all 4 macOS previews (`ChatView`, `AppSettingsView`, `ModelCenterView`, `TelemetryChartView`), and fixed:
   - Clipped `"M"` segmented picker label in `TelemetryChartView` `Benchmark History` (`.labelsHidden()` + `.accessibilityLabel("Benchmark Metric")`).
   - Spurious floating scroll-to-bottom button over short chats in `ChatTranscriptView` (`isNearBottom = true` when `contentSize.height <= containerSize.height + 1`).
   - Inaccurate scheme wording in `DebugPerformanceBanner` (`"Switch the active scheme's Run configuration to Release..."` + EN/FR `Localizable.xcstrings`).
   - Card container accessibility grouping in `ModelCatalogRow` (`.accessibilityElement(children: .contain)`).
7. **Website vs `MrFlappy0/Local-MLX-site`**: Confirmed `https://github.com/MrFlappy0/Local-MLX-site.git` exists (`refs/heads/main` at `6b2bd52`), while `Local MLX` has no submodule, remote, or workflow deploying `website/` to it. Local CI `website-check` passed against `website/`.

### Measured Performance (Authorized Live HF + M5 Pro 24 GB)
- **Authorized Model**: `mlx-community/Qwen3-0.6B-4bit` (`596,049,920` params, `9` files, `351,383,618` bytes total / `335,450,584` weight bytes, rev `73e3e38d981303bc594367cd910ea6eb48349da8`).
- **HF Download / Cancel / Retry**: Mid-flight cancellation threw `CancellationError` cleanly (`didCancelCleanly: true`), retry progressed through `.preparing` -> `.resolvingFiles` -> `.downloading` (`351,383,618` bytes) -> `.verifying`, registered in an isolated temp repository, and loaded into `LocalChatEngine` in **0.485 s** (`335.38 MB` model weights, `597.74 MB` active Metal memory -> `262.36 MB` after `unload()`).
- **M5 Pro MLX Benchmarks (`LocalChatEngine.runBenchmarkSuite`, 3 runs/profile, seed `42`, `61` prompt -> `43` output tokens, `Nominal` thermal state, Debug `-Onone` test host)**:
  - `.balanced`: median **27.7 tok/s** decode (peak **27.7 tok/s**), median **684.1 tok/s** prefill (warm peak **785.1 tok/s**), median **92.4 ms** TTFT (warm min **79.8 ms**), peak Metal **665.7 MB**.
  - `.maxPerformance`: median **28.4 tok/s** decode (peak **28.8 tok/s**), median **763.0 tok/s** prefill (warm peak **792.6 tok/s**), median **82.0 ms** TTFT (warm min **79.5 ms**), peak Metal **680.7 MB**.

### Final Phase 3 Verification
| Check | Tool / Command | Observed Result |
|---|---|---|
| macOS Unit Tests (Debug) | Xcode MCP `RunAllTests` (`Local MLX`, `My Mac`) | **90 passed, 0 failed, 0 skipped** (89 baseline + 1 new HTTP UTF-8 test) |
| macOS Release Build | Xcode MCP `BuildProject` (`Local MLX`, `My Mac`) | **Build Succeeded** (0 errors, 109.4s) |
| iOS Simulator Release Build | Xcode MCP `BuildProject` (`Local MLX` + `LocalMLXWidgets`, `iPhone 18 Pro`) | **Build Succeeded** (0 errors, 41.6s) |
| Website Static Integrity | CI Python check on `website/` | **Passed** |
| Patch Whitespace Check | `git diff --check` | Exit code **0** |

---

## 7. Final Phase 4: Architecture Decoupling, Download Pipeline, Benchmarks, Skills Center & Native UI

### Root Causes & Fixes Implemented
1. **Model-Independent Conversation Access (`LocalChatViewModel.swift`, `AppCoordinator.swift`, `LocalModelLibrary.swift`, `ChatHeaderView.swift`, `ChatView.swift`)**:
   - Root cause: Opening a conversation checked `loadedModelID != conversation.modelID` and threw `"Load the conversation's local model before restoring this history."`, while `ChatView` eagerly loaded models on selection change and replaced the transcript with `"Couldn't Load Model"` + a duplicate modal `.alert`.
   - Fix: Separated persisted conversation selection (`conversationModelID` / `conversationModelName`) from engine loaded state (`loadedModelID`), defaulted `autoLoadsSelectedModel = false`, deferred engine rehydration until `send` / `regenerate`, added `conversationSwitchGeneration` cancellation/staleness protection, and replaced blocking errors with non-destructive inline status banners (`Model Not Installed`, load retry, compatible model switcher). Covered by 8 new Swift Testing cases in `Local MLXTests/ConversationDecouplingTests.swift`.
2. **Hugging Face Download Progress (`ModelCatalogModels.swift`, `ModelCenterService.swift`, `ModelCatalogRow.swift`, `ModelCatalogDetailSheet.swift`)**:
   - Root cause: `ModelCenterDownloadRateSampler` forwarded raw SDK counter strings (`"Downloading 15947370 of 4623782544"`) as `currentFileName`, integer formatting rounded `0.345%` down to `0%`, and gaps between callbacks cleared speed/ETA to `nil` with no `"Calculating speed..."` feedback.
   - Fix: Added `sanitizeCurrentFileName(_:)`, decimal percentage formatting below `1%` (`0.3%`), a 10s sliding window with EMA smoothing (`alpha = 0.35`), honest `"Calculating speed..."` state, and unified `ModelDownloadProgressSection` across rows and detail sheets.
3. **Debug vs. Release Discrepancy & Permanent Benchmark Suite (`LocalChatEngine.swift`, `GenerationMetrics.swift`, `BenchmarkHistoryStore.swift`, `TelemetryChartView.swift`, `MLXBenchmarkHarnessTests.swift`, `docs/BENCHMARKS.md`)**:
   - Confirmed `Local MLX.xcscheme` runs `TestAction` in `Debug` (`-Onone`) while `LaunchAction` runs `Release` (`-O`), and documented the macOS App Sandbox TCC container boundary for `~/Library/Containers/com.theonoel.LocalMLX/`. Lifted `executeBenchmark` 256-token cap to `2048`, added wall-clock `ContinuousClock` decode speed, `firstVisibleTokenTime`, `reasoningTokenCount`, active/cache Metal memory, `isDebugBuild` labeling, in-app **Run 5-Profile Suite**, and permanent gated CLI harness `MLXBenchmarkHarnessTests`.
4. **Native Skills Center (`LocalSkill.swift`, `LocalSkillStore.swift`, `SkillsCenterView.swift`, `docs/SKILLS.md`)**:
   - Built a portable user-facing `SKILL.md` skills ecosystem with 10 MIT-licensed built-in skills, safe import of `.md` files, directories, macOS `.zip` archives (pre-extraction path-traversal, entry-count, size, and symlink checks), explicit user-approved GitHub `SKILL.md` URL preview, progressive `LocalSkillContextBudget` injection, `/skill` command, and static detection (non-execution) of bundled scripts. Covered by 7 regression tests in `Local MLXTests/LocalSkillStoreTests.swift`.
5. **Apple-Native System Settings & MCP Ecosystem (`AppSettingsView.swift`, `MCPIntegrationsView.swift`, `LocalMCPClientService.swift`, `ContentView.swift`, `ChatSupportViews.swift`, `Localizable.xcstrings`)**:
   - Redesigned Settings into a searchable macOS System Settings-style split grouped `Form` (`HSplitView` + `LazyVStack` navigation on macOS 27.2), added 8 categorized disabled-by-default MCP presets (`Files & Documents`, `Development`, `Productivity`, `Research`, `Data`), `LocalModelToolCallingSupport` model compatibility classification, secret-redacted config export/import, and 74 new EN/FR entries in `Localizable.xcstrings`.
6. **Code Quality, Security & Open-Source Polish (`LocalMLXTheme.swift`, `.gitignore`, `.graphifyignore`, `README.md`, `CONTRIBUTING.md`, `SECURITY.md`, `CHANGELOG.md`, `website/`)**:
   - Removed genuinely unused `LocalMLXGlassContainer`; replaced `String(decoding:as:)` with failable UTF-8 decoding in `SkillsCenterView` & `LocalSkillStore`; cleaned `Local MLXTests` lint/test fixture strings; protected `.serena/`, `graphify-out/`, and signing material in `.gitignore`; added MIT `docs/SKILLS.md` & `CHANGELOG.md`; updated international English docs and `website/`.
