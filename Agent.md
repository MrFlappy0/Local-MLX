# Agent Context — Local MLX

**Local MLX** is a native SwiftUI client built for Apple Silicon that runs **MLX LLMs and VLMs (`mlx-swift-lm`) strictly on-device** across **macOS 27.0+** and **iOS / iPadOS 27.0+**.

> Source of truth remains the Swift source code and Xcode configuration inside `Local MLX.xcodeproj`.

## Platform, Toolchain & Targets

- **Xcode**: `27.3` (`MACOSX_DEPLOYMENT_TARGET = 27.0`, `IPHONEOS_DEPLOYMENT_TARGET = 27.0`)
- **Swift Concurrency**: `SWIFT_VERSION = 6.0`, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`, `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES`
- **No visionOS**: visionOS build settings and XR compatibility are explicitly disabled (`SUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD = NO`)
- **Targets**:
  - `Local MLX` (`com.theonoel.LocalMLX`) — primary macOS & iOS/iPadOS SwiftUI app
  - `LocalMLXWidgets` (`com.theonoel.LocalMLX.Widgets`) — WidgetKit widgets + Live Activity (`LocalMLXShared`), App Group `group.com.theonoel.LocalMLX`
  - `Local MLXTests` — **160** Swift Testing `@Test` cases across **24** `@Suite`s (159 deterministic unit/integration tests + 1 opt-in `TEST_RUNNER_LOCAL_MLX_RUN_BENCHMARKS=1` benchmark suite)

## Architecture & Screen Map

- **Navigation Shell (`ContentView`, `IOSRootView`, `MacOSRootView`)**:
  - macOS & iPadOS regular: `NavigationSplitView`. The sidebar lists Projects and Chats with `Settings` at the bottom; in the settings area (`AppSection.isSettingsArea`) it switches to the grouped settings list (`SettingsGroup`) with an `App` back button
  - iPhone compact: full-screen chat, sliding drawer for chats, settings in a sheet (no tab bar)
  - `Chat | Compare` segmented switch (`ModeSwitcher`); model picker and MCP toggle live in the composer (`ComposerModelMenu`)
- **Core Workspaces & Views (`Local MLX/Views/`)**:
  - **Chat (`ChatView`, `ComposerModelMenu`, `ChatTranscriptView`, `ChatComposerView`, `ChatInspectorView`, `ChatSupportViews`)**: model-independent conversation loading, lazy MLX model activation, message branching, Markdown syntax highlighting, off-main-thread `ImageIO` thumbnail downsampling, on-device speech dictation (`OnDeviceSpeechInput`), speech playback (`ResponseSpeechPlaybackControls`), **16** slash commands (`/offthink`, `/onthink`, `/new`, `/clear`, `/model`, `/discover`, `/bench`, `/unload`, `/system`, `/skill`, `/temp`, `/profile`, `/keepalive`, `/export`, `/inspector`, `/help`), and explicit per-call MCP tool approval banners.
  - **Telemetry & Benchmarks (`TelemetryChartView`, `PerformanceDashboardSheet`)**: Swift Charts decode speed, prefill tok/s, TTFT, Metal unified memory breakdown (`Weights`, `KV / Cache`, `Free`), thermal state badge, 5-profile benchmark suite (`Automatic`, `Energy Efficient`, `Balanced`, `Maximum Performance`, `Low Memory`), JSON/CSV export.
  - **Hugging Face & Local Library (`ModelCenterView`, `ModelCatalogRow`, `ModelCatalogDetailSheet`, `ModelLibraryView`, `ModelSetupWizardView`, `ModelComparisonView`)**: byte-weighted download progress (`HubCache`), smoothed speed/ETA with heartbeat sampler, compatibility pre-checks and RAM estimates clearly framed as estimates (never falsely guaranteeing MLX loadability before device load).
  - **Document Workspaces (`DocumentWorkspaceView`, `LocalDocumentExtractor`, `LocalDocumentWorkspaceStore`)**: on-device PDFKit, Vision OCR, and BM25 + `NaturalLanguage` chunk retrieval with deterministic SHA-256 cached chunk vectors. Files can be dropped on the screen, each shows its index state, and a question asked there opens a new chat. A project can use a workspace and keep its own memory.
  - **Voice Studio (`VoiceStudioView`, `MeetingStudio`, `MeetingRecorder`, `MeetingStore`, `TextTranslation`)**: meeting recording after a consent reminder, on-device transcription and notes (summary, decisions, actions), Apple on-device translation read aloud with installed voices; recordings stay in a private folder outside backups; no voice cloning.
  - **Skills (`SkillsCenterView`, `LocalSkillStore`)**: **33** built-in skills (each with steps, output format and checks) across **7** categories (`Development`, `Writing`, `Research`, `Analysis`, `Planning`, `Productivity`, `Custom`), `12,000`-char (`~3,000`-token) system context ceiling, ZIP pre-scan (`5 MiB` / `60` entries, symlink rejection), zero-redirect GitHub Markdown import (`512 KB`), zero script execution.
  - **Assistant (`AvatarStudioView`, `AgentProfileSheet`, `AgentProfile`)**: avatar drawn in code (`LocalMLXShared/`, shared with widgets; a saved look reads back field by field) and one on-device profile (name, tone, instructions, allowed tools) added before the chat's own instruction. Allowed tools only limit what the model calls on its own. The profile is not synced to iCloud or included in backups.
  - **MCP & Integrations (`MCPIntegrationsView`, `LocalMCPClientService`)**: **3** native built-in capabilities (`PDFKit & Vision OCR`, `Document Workspaces`, `Speech Input`) + a catalog of **30** disabled-by-default servers, each with source link, permissions and a Terminal bridge command the user runs (the app launches nothing and connects on `127.0.0.1`) (HTTP with redirects blocked and `2 MB` cap, mandatory per-call user confirmation). `stdio` servers are compiled only with `LOCALMLX_COMMAND_SERVERS`, unset in releases (App Store rules 2.4.5 and 2.5.2).
  - **Local API (`LocalAPIServer`, `LocalAPIServerSettingsView`)**: `127.0.0.1` loopback HTTP/1.1, configurable port (`1–65535`), Keychain Bearer auth, `30 req/min` rate limit, single-flight serialized turns, `300 s` timeout.
  - **Settings (`AppSettingsView`)**: **10** categories (`General`, `Appearance`, `Chat & Generation`, `Performance`, `Models & Storage`, `iCloud Sync`, `Skills`, `MCP & Integrations`, `Local API`, `Privacy & About`) + **Localization**: English (`en`) source default with 100% French (`fr`) parity in `Local MLX/Localizable.xcstrings` (`1,422` keys) and `LocalMLXWidgets/Localizable.xcstrings` (`17` keys).

## Privacy & iCloud Drive Scope (`iCloudConversationSyncService`)

- Opt-in via iCloud Drive container `iCloud.com.theonoel.LocalMLX`.
- **Syncs when enabled**: conversations, message branches, titles, pinned flags, project labels, 90-day tombstones, non-destructive conflict copies, custom system prompts, each project's memory choice and, with memory sync on, the facts of projects that keep their own memory.
- **Strictly on-device**: project instructions, skills and workspace links, model weights, Hugging Face download caches, Document Workspaces and embeddings, Local API Bearer tokens, MCP configs/secrets, inference, OCR, and speech processing.
