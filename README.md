# Local MLX

[![Swift 6.4](https://img.shields.io/badge/Swift-6.4-F05138?logo=swift&logoColor=white)](https://swift.org)
[![Platforms](https://img.shields.io/badge/Platforms-macOS%20%7C%20iOS%20%7C%20iPadOS-0A84FF?logo=apple&logoColor=white)](https://developer.apple.com)
[![MLX Swift LM](https://img.shields.io/badge/mlx--swift--lm-3.33.0-2E6BE6)](https://github.com/ml-explore/mlx-swift-lm)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

**Local MLX** is a native **macOS, iOS, and iPadOS** AI inference workstation built with **Swift 6** and **SwiftUI** for running Large Language Models (LLMs) and Vision-Language Models (VLMs) entirely on **Apple Silicon** via `mlx-swift-lm` (`3.33.0`) and `mlx-swift` (`0.33.1`).

Built with a **privacy-first**, **model-independent** architecture, Local MLX pairs native Apple interface ergonomics (System Settings-style grouped preferences, compact workspace chrome, Liquid Glass on supported OS versions, macOS menu bar extra, Widgets, Live Activities / Dynamic Island, App Intents, and opt-in iCloud Drive sync) with an adaptive Metal memory engine, a **Native Skills Center**, a categorized **MCP & Integrations Ecosystem**, hybrid local RAG, and a loopback OpenAI-compatible Local API.

---

## Table of Contents

- [Key Features](#key-features)
- [Interface Previews](#interface-previews)
- [Architecture](#architecture)
- [MLX Performance & Reproducible Benchmarks](#mlx-performance--reproducible-benchmarks)
- [Supported Apple Silicon Hardware](#supported-apple-silicon-hardware)
- [Native Skills Center](#native-skills-center)
- [MCP & Integrations Ecosystem](#mcp--integrations-ecosystem)
- [Local OpenAI API & Hybrid RAG](#local-openai-api--hybrid-rag)
- [Privacy, Security & iCloud Sync](#privacy-security--icloud-sync)
- [Build & Test Instructions](#build--test-instructions)
- [Contributing, Changelog & License](#contributing-changelog--license)

---

## Key Features

### 1. Model-Independent Conversations & Lazy Lifecycle
- **Always-Readable History**: Saved conversations, message branches (`< 1/2 >`), attachments, and metadata open instantaneously even when no model is loaded, another model is active, the original model was deleted, or a conversation arrived via iCloud Drive on another Mac/iPhone without that model installed.
- **Lazy On-Demand Loading**: Browsing history never allocates gigabytes of Metal GPU memory. Models load on demand when you send or regenerate a prompt, with clean inline status pills (`Selected`, `Unloaded`, `Loading`, `Ready`, `Generating`, `Model Not Installed`) and non-blocking inline recovery actions.

### 2. Byte-Weighted Hugging Face Download Manager
- **Continuous Sub-1% Progress**: Accurate byte-weighted aggregation displays decimal precision below `1%` (e.g., `0.3% · 15.9 MB / 4.62 GB`) instead of rounding early transfer progress down to `0%`, while sanitizing raw SDK counters out of the UI.
- **Smoothed Transfer Speed & Lifecycle Stages**: Computes live transfer speed via a 10-second sliding-window EMA (`Calculating speed...` until sufficient samples exist), remaining ETA, and cleanly separated `Preparing`, `Resolving Files`, `Downloading`, `Verifying`, and `Installing` stages with full `HubCache` cancel/retry support.

### 3. Native MLX Engine & Swift Charts Telemetry
- **Text (LLM) & Vision (VLM)** via `LLMModelFactory` and `VLMModelFactory`.
- **Five Adaptive Performance Profiles**: `Automatic`, `Energy Efficient`, `Balanced`, `Maximum Performance`, and `Low Memory`, dynamically tuned via Metal `recommendedMaxWorkingSetSize`, `WiredMemoryTicket`, GPU family, P-cores, thermal state, and Low Power Mode.
- **Live Swift Charts Dashboard (`TelemetryChartView`, `PerformanceDashboardSheet`)**: Real-time decode curve (`tok/s`), average and peak speeds, TTFT (first generated vs. first visible token), prefill throughput, unified memory breakdown (Weights · KV/Cache · Free), thermal state, `Short Burst` flags on ultra-short outputs, **Run 5-Profile Suite**, and reproducible **JSON / CSV** export.

### 4. Native Skills Center (`SKILL.md`)
- Manage **10 MIT-licensed built-in skills** or import your own `.md` / `SKILL.md` files, folders, macOS `.zip` archives, or user-approved GitHub `SKILL.md` URLs.
- Includes `/skill <name>` composer autocomplete, per-conversation toggles, progressive token-budget management (`LocalSkillContextBudget`), and non-executing static warnings for any bundled script files. See [docs/SKILLS.md](docs/SKILLS.md).

### 5. Expanded MCP & Integrations Ecosystem
- **Categorized Catalog**: Built-in native Apple capabilities (*PDFKit & Vision OCR*, *Local BM25 Document Workspaces*, *On-Device Speech*) separated clearly from **8 curated, disabled-by-default MCP presets** across *Files & Documents*, *Development*, *Productivity*, *Research*, and *Data*.
- **Model Tool-Calling Compatibility**: Conservative classifier (`Supported`, `Experimental`, `Unsupported`, `Unverified`) per model architecture/size, live connection diagnostics, schema inspection, and secret-redacted JSON import/export.

### 6. Apple-Native UI, System Settings & O(L) Markdown
- System Settings-inspired grouped `Form` layout across 10 searchable categories (`General`, `Appearance`, `Chat & Generation`, `Performance`, `Models & Storage`, `Skills`, `MCP & Integrations`, `Local API`, `iCloud Sync`, `Privacy & About`).
- Linear-time `O(L)` syntax highlighting across 12+ languages, LaTeX math, GFM tables, and sandboxed offline `WKWebView` HTML/SVG/Mermaid artifact previews hardened with strict CSP.

---

## Interface Previews

Rendered directly from SwiftUI builds on Apple Silicon:

| Unloaded Conversation Browsing | Byte-Weighted Download Stages |
|---|---|
| ![Unloaded Conversation](website/assets/preview-unloaded-conversation.png) | ![Download Progress](website/assets/preview-download-progress.png) |

| Native Skills Center | Performance & Telemetry Dashboard |
|---|---|
| ![Skills Center](website/assets/preview-skills-center.png) | ![Telemetry Dashboard](website/assets/preview-telemetry.png) |

| Apple-Native Grouped Settings | Hugging Face Model Catalog |
|---|---|
| ![Grouped Settings](website/assets/preview-settings.png) | ![Model Catalog](website/assets/preview-model-catalog.png) |

---

## Architecture

Local MLX enforces **Swift 6 strict concurrency** (`@MainActor` `@Observable` presentation + isolated `actor` engines/stores):

```mermaid
flowchart TD
    UI["SwiftUI Views (ContentView, ChatView, SkillsCenterView, MCPIntegrationsView, AppSettingsView)"] --> Coord["AppCoordinator (@MainActor)"]
    Coord --> VM["LocalChatViewModel (@MainActor / @Observable)"]
    Coord --> Lib["LocalModelLibrary & ModelLibraryRepository"]
    Coord --> API["LocalAPIServer (NWListener 127.0.0.1)"]
    Coord --> Sync["iCloudConversationSyncService (opt-in)"]

    VM --> Engine["LocalChatEngine (actor MLX)"]
    VM --> ConvStore["LocalConversationStore (actor JSON)"]
    VM --> SkillStore["LocalSkillStore (actor SKILL.md)"]
    VM --> DocStore["LocalDocumentWorkspaceStore (actor BM25 + Vectors)"]
    API --> Engine

    Engine --> MLX["mlx-swift-lm (LLMModelFactory / VLMModelFactory / WiredMemoryTicket)"]
    VM --> Shared["LocalMLXShared (Live Activity & WidgetSnapshot App Group)"]
    Shared --> Widgets["LocalMLXWidgets (WidgetKit & Dynamic Island)"]
    MCPView["MCPIntegrationsView"] --> MCP["LocalMCPClientService (JSON-RPC stdio / loopback HTTP+SSE)"]
```

---

## MLX Performance & Reproducible Benchmarks

Local MLX separates **controlled Debug (`-Onone`) harness measurements** from **Release (`-O`) execution** so benchmark comparisons stay transparent and reproducible:

| Model (`4-bit`) | Condition & Build | Decode Throughput | Prefill / Latency | Peak Metal Memory |
|---|---|---|---|---|
| `mlx-community/Qwen3-0.6B-4bit` | Controlled Test Harness · Debug (`-Onone`) · Balanced (3 runs, 61→43 tok, seed 42) | **27.7 tok/s** median | `684.1 tok/s` · `92.4 ms` TTFT | `665.7 MB` |
| `mlx-community/Qwen3-0.6B-4bit` | Controlled Test Harness · Debug (`-Onone`) · Max Perf (3 runs, 61→43 tok, seed 42) | **28.4 tok/s** (`28.8` peak) | `763.0 tok/s` · `82.0 ms` TTFT | `680.7 MB` |
| `mlx-community/Qwen3-0.6B-4bit` | User-Observed Release App (`-O`) · Sustained 1,024 tok (Thinking On) | **~150.2 tok/s** (observed) | `54.9 tok/s` · `0.94 s` visible | `477.4 MB` |
| `mlx-community/Qwen3-8B-4bit` | User-Observed Release App (`-O`) · Sustained 1,024 tok (Thinking On) | **~48.5 tok/s** (observed) | `227.9 tok/s` · `1.04 s` visible | `4.55 GB` |

*All figures above were observed on an Apple M5 Pro (24 GB Unified Memory). Always distinguish Debug (`-Onone`) test-host numbers from Release (`-O`) application runs (`LaunchAction` uses `Release`). Full methodology, CLI commands (`MLXBenchmarkHarnessTests`), and sandbox container notes are documented in [docs/BENCHMARKS.md](docs/BENCHMARKS.md).*

---

## Supported Apple Silicon Hardware

| Platform | Supported Silicon | Adaptive Behavior |
|---|---|---|
| **Mac** | M1, M2, M3, M4, M5+ (Base / Pro / Max / Ultra) & future Apple Silicon | Metal `recommendedMaxWorkingSetSize`, dynamic `WiredMemoryTicket`, 5 profiles |
| **iPad** | M1, M2, M4, M5+ & supported A-series iPads | Adaptive `NavigationSplitView`, M-series RAM headroom |
| **iPhone** | iPhone 16 Pro / Pro Max (A18 Pro), A19 / A19 Pro, A17 Pro, A16 Bionic+ | Anti-Jetsam wired caps, thermal step-down, Live Activities |

*Note: Physical iOS/iPadOS deployment requires an Apple Developer signing profile with matching App Group / iCloud capabilities.*

---

## Native Skills Center

- Supports **single `.md` / `SKILL.md` files**, **skill directories**, **validated `.zip` packages (macOS)**, and **explicit user-approved GitHub URL imports**.
- Progressive context budgeting injects active skill instructions cleanly into prompts without triggering eager model downloads or loads.
- Full specification and authoring guide: [docs/SKILLS.md](docs/SKILLS.md).

---

## MCP & Integrations Ecosystem

Configure integrations under **Settings → MCP & Integrations** (or the dedicated MCP inspector):
- **8 Curated Presets (All Disabled by Default)**: *Filesystem (Documents)*, *Filesystem (Downloads)*, *Git Local*, *SQLite Local*, *CSV / Structured Data*, *Wikipedia Reference (Local MCP)*, *Apple Documentation Local HTTP*, and *Localhost HTTP MCP*.
- **Security Controls**: HTTP servers are restricted to loopback (`127.0.0.1` / `localhost`) with `3xx` redirects blocked; every tool call requires one-time user approval because server-provided read-only claims are unverified; stdio launches are restricted to `npx` and `uvx`; configuration exports redact token/secret arguments by default and re-import disabled.

---

## Local OpenAI API & Hybrid RAG

Start the local loopback API from **Settings → Local API** (off by default, bound strictly to `127.0.0.1`). It accepts one generation at a time, limits accepted completions to 30 per minute, and ends an unfinished generation stream after five minutes. Requests rejected by the concurrency or rate limits receive HTTP 429; a non-streaming generation timeout receives HTTP 504.

```bash
# Health check
curl -H "Authorization: Bearer YOUR_TOKEN" http://127.0.0.1:12345/v1/health

# OpenAI-compatible chat completion
curl http://127.0.0.1:12345/v1/chat/completions \
  -H "Authorization: Bearer YOUR_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"model":"LOADED_MODEL_ID","messages":[{"role":"user","content":"Hello Local MLX"}]}'
```

Attached PDFs (`PDFKit`), images (`Vision` OCR), Markdown, text, and CSV files are indexed locally in `LocalDocumentWorkspaceStore` using BM25 + on-device `NLEmbedding` vectors with verifiable source citations.

---

## Privacy, Security & iCloud Sync

- **Zero accounts, zero analytics, zero third-party telemetry SDKs.**
- **Skills & MCP isolation**: Imported skills cannot execute shell commands or escalate permissions; MCP tool responses are treated as untrusted content.
- **Opt-in iCloud Drive Sync**: Disabled by default; syncs only conversations, branches, titles, projects, pinned state, custom prompt presets, and non-sensitive preferences via `NSFileCoordinator` with timestamped tombstones. Model weights, GPU caches, API keys, MCP secrets, and local documents never leave your device.
- Details: [SECURITY.md](SECURITY.md) & [website/privacy.html](website/privacy.html).

---

## Build & Test Instructions

Requirements: **Apple Silicon Mac** running **Xcode 27.2+** (macOS 27.2 / iOS 27.2 SDKs).

```bash
# Run macOS Swift Testing suite
xcodebuild -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "platform=macOS" test

# Build macOS Release (-O)
xcodebuild -project "Local MLX.xcodeproj" -scheme "Local MLX" -configuration Release -destination "platform=macOS" build

# Build iOS Simulator Release
xcodebuild -project "Local MLX.xcodeproj" -scheme "Local MLX" -configuration Release -destination "generic/platform=iOS Simulator" CODE_SIGNING_ALLOWED=NO build

# Verify website static links
python3 -m pathlib >/dev/null 2>&1 || true # Run .github/workflows/ci.yml website-check script
```

---

## Contributing, Changelog & License

- **Recommended GitHub Topics**: `apple-silicon`, `mlx`, `mlx-swift`, `swiftui`, `macos`, `ios`, `local-llm`, `vlm`, `mcp`, `privacy-first`, `swift-6`, `on-device-ai`
- **Contributing**: See [CONTRIBUTING.md](CONTRIBUTING.md)
- **Changelog**: See [CHANGELOG.md](CHANGELOG.md)
- **Security**: See [SECURITY.md](SECURITY.md)
- **License**: **MIT License** — Théo Noël / `@MrFlappy0` ([LICENSE](LICENSE))
