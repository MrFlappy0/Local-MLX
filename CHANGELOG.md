# Changelog

All notable changes to **Local MLX** are documented in this file.

## [Unreleased]

### Reliability
- Conversation rollbacks no longer drop engine-restore failures silently: the chat shows a notice and the engine is resynchronized before the next message.
- Benchmark results that fail to save to history now report an error instead of being discarded silently.
- Opening a conversation from a deep link or Handoff now reports an unreadable conversation file instead of failing silently.
- The "Thinking" state is now part of the generation state, so it cannot outlive a generation or be set by a late stream batch.
- Chat toolbar, message actions, citations and the artifact preview now expose VoiceOver hints that match their visible help text.
- Settings shortcuts (models, history, generation, Local API) reopen the main window when it was closed, and the Settings sidebar and Local API port field no longer truncate longer French labels.
- MCP tool discovery and tool calls go through an injectable client, so chat view-model tests no longer depend on the shared MCP service.

### Platform & Toolchain Modernization
- Targeted **macOS 27.0+** and **iOS / iPadOS 27.0+** exclusively on **Xcode 27.3** (`Swift 6.0`, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`, `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES`).
- Removed visionOS targets and disabled Apple Vision Pro compatibility (`SUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD = NO`).
- Added `PrivacyInfo.xcprivacy` manifests for both `Local MLX` and `LocalMLXWidgets`, configured `ITSAppUsesNonExemptEncryption = NO` in `Local MLX-Info.plist`, and scoped security-scoped bookmark entitlements for macOS sandboxed folders.
- Refined WidgetKit widgets (`LocalMLXWidgets`) and iOS Live Activities (`LocalMLXLiveActivity`) with dedicated French/English localization (`LocalMLXWidgets/Localizable.xcstrings`).

### User Interface Redesign & Localization Parity
- Redesigned core screens across Chat, History, Document Workspaces, Model Center, Hugging Face Discover, Skills Center, MCP Integrations, Telemetry & Benchmarks, and 9-category Settings (`General`, `Chat & Generation`, `Performance`, `Models & Storage`, `iCloud Sync`, `Skills`, `MCP & Integrations`, `Local API`, `Privacy & About`).
- Made compact iOS drawer/sheet navigation (`sidebarLink`, `.searchable`, `DocumentWorkspaceView` sheet, `FirstLaunchPresentationView` iPad/Back controls) and macOS/iPad regular split views adaptive without fixed-width truncation.
- Wrapped telemetry charts, benchmark history pickers, inspector sheets, attachment thumbnails (off-main-thread `ImageIO` downsampling), and form sheets in native `ViewThatFits`, `LabeledContent`, `LocalMLXFlowLayout`, and `confirmationDialog` confirmation gates.
- Eliminated bare `String(localized:)` UI calls in favor of `@Environment(\.locale)`-aware `localizedString(..., locale:)` and `LocalizedStringKey` across views and completed French translation coverage (`1,415` keys in main app catalog, `17` keys in widgets, `0` untranslated entries).

### Engine, Concurrency, Persistence & Security Hardening
- **LocalSkillStore**: Pre-scans ZIP imports for size/entry caps and symlinks, prevents `unzip` pipe deadlocks with non-blocking pipe collection, enforces zero-redirect GitHub Markdown fetches (`512 KB` limit), writes atomic UUID quarantine files with `schemaVersion`, and strictly blocks script execution.
- **LocalDocumentExtractor & Workspaces**: Rejects symlinks, adds `autoreleasepool` and cancellation checks across PDF page extraction, and caches deterministic SHA-256 chunk embeddings in `LocalDocumentWorkspaceStore`.
- **Chat Lifecycle & Reliability (`LocalChatViewModel`, `LocalConversationStore`, `ModelCenterService`)**: Prevents auto-unload self-cancellation, throttles live throughput telemetry updates cleanly, preserves rollback messages during response regeneration, adds heartbeat download progress sampling, and preserves corrupt file recovery quarantine without false data-loss handling.
- **iCloud Drive Sync**: Refined opt-in sync clarity across `iCloud.com.theonoel.LocalMLX` (syncing conversations, branches, titles, pinned flags, projects, 90-day tombstones, conflict copies, and custom prompts while keeping models, caches, workspaces, API keys, and MCP configs strictly local).

### Documentation & Static Website
- Aligned `Agent.md`, `docs/SKILLS.md`, `SECURITY.md`, `CONTRIBUTING.md`, and `CHANGELOG.md` with verified implementation details.
- Rewrote `README.md` and redesigned `website/` (`index.html`, `docs.html`, `privacy.html`, `styles.css`, `app.js`) with Studio Light & Obsidian Dark themes and full bilingual English/French parity.

## [1.0] - Initial Baseline
- First complete release featuring native Apple Silicon MLX chat (`LLMModelFactory` & `VLMModelFactory`), Hugging Face byte-weighted downloads, BM25 + `NaturalLanguage` Document Workspaces, Native Skills Center, MCP Integrations, loopback OpenAI API server, Swift Charts benchmark telemetry, and iCloud Drive conversation sync.
