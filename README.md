<div align="center">

<a href="https://localmlx.mrflappy.com/website/"><img src="website/assets/readme-banner.jpg" alt="Local MLX: AI that stays on your device" width="100%" /></a>

<h1><img src="website/assets/app-icon.png" alt="" width="44" height="44" align="center" /> Local MLX</h1>

<h3>Open models, running on your iPhone, iPad and Mac.</h3>

No account to create. No server in the middle. Your chats and documents are processed on your device.

<p>
  <img src="https://img.shields.io/badge/macOS-27%2B-000000?style=for-the-badge&logo=apple" alt="macOS 27 or later" />
  <img src="https://img.shields.io/badge/iOS%20%2F%20iPadOS-27%2B-000000?style=for-the-badge&logo=apple" alt="iOS and iPadOS 27 or later" />
  <img src="https://img.shields.io/badge/Swift-6-F05138?style=for-the-badge&logo=swift&logoColor=white" alt="Swift 6" />
  <img src="https://img.shields.io/badge/MLX-Swift-0A84FF?style=for-the-badge" alt="MLX Swift" />
  <img src="https://img.shields.io/badge/License-MIT-2EA043?style=for-the-badge" alt="MIT License" />
</p>

<p>
  <a href="https://localmlx.mrflappy.com/website/"><b>Website</b></a> ·
  <a href="#build-test--verify"><b>Build it</b></a> ·
  <a href="docs/SKILLS.md">Skills</a> ·
  <a href="docs/BENCHMARKS.md">Benchmarks</a> ·
  <a href="SECURITY.md">Security</a> ·
  <a href="CONTRIBUTING.md">Contributing</a>
</p>

</div>

---

<p align="center">
  <img src="docs/app-store/submission/screenshots/iphone-6.3-1206x2622/iphone-01-chat.png" alt="A chat answered on device" width="31%" />
  <img src="docs/app-store/submission/screenshots/iphone-6.3-1206x2622/iphone-02-models.png" alt="Model suggestions for this iPhone" width="31%" />
  <img src="docs/app-store/submission/screenshots/iphone-6.3-1206x2622/iphone-03-skills.png" alt="Built-in Skills" width="31%" />
</p>

## What you get

<table>
<tr>
<td width="33%" valign="top"><h3>💬 Private chat</h3>Text and vision models through <code>mlx-swift-lm</code>, or Apple Intelligence where available. Branches, projects, private chats.</td>
<td width="33%" valign="top"><h3>📄 Your documents</h3>PDFs, code, text and scans, read on device with OCR and hybrid search. Sources are shown.</td>
<td width="33%" valign="top"><h3>🧠 The right model</h3>Browse Hugging Face. See the size and whether it is likely to fit in memory before you download.</td>
</tr>
<tr>
<td valign="top"><h3>✨ 43 Skills</h3>Reusable instructions for code, writing, research and planning. Text only: no script ever runs.</td>
<td valign="top"><h3>🎙️ Voice &amp; system</h3>Dictation, read aloud, widgets, Live Activities, share sheet, Spotlight and Handoff.</td>
<td valign="top"><h3>🔌 For developers</h3>A local OpenAI-compatible API, and MCP tools you approve call by call.</td>
</tr>
</table>

## On iPad

<p align="center">
  <img src="docs/app-store/submission/screenshots/ipad-13-2064x2752/ipad-01-chat.png" alt="Chat on iPad" width="31%" />
  <img src="docs/app-store/submission/screenshots/ipad-13-2064x2752/ipad-02-models.png" alt="Model details on iPad" width="31%" />
  <img src="docs/app-store/submission/screenshots/ipad-13-2064x2752/ipad-03-skills.png" alt="Skills on iPad" width="31%" />
</p>

> [!NOTE]
> Local MLX requires **macOS 27** or **iOS / iPadOS 27**, on Apple silicon. It is built with Xcode 27.3 and Swift 6 strict concurrency. visionOS is not supported.

---

## Table of Contents

- [Architecture Overview](#architecture-overview)
- [Workspace Walkthrough](#workspace-walkthrough)
  - [Model-Independent Conversations & Lazy Lifecycle](#1-model-independent-conversations--lazy-lifecycle)
  - [Hugging Face Catalog & Byte-Weighted Downloads](#2-hugging-face-catalog--byte-weighted-downloads)
  - [Apple Silicon MLX Engine & Swift Charts Telemetry](#3-apple-silicon-mlx-engine--swift-charts-telemetry)
  - [Document Workspaces & On-Device Hybrid RAG](#4-document-workspaces--on-device-hybrid-rag)
  - [Native Skills Center (Zero Script Execution)](#5-native-skills-center-zero-script-execution)
  - [MCP Integrations & Native Apple Tools](#6-mcp-integrations--native-apple-tools)
  - [Loopback Local API Server](#7-loopback-local-api-server)
- [Privacy & Opt-In iCloud Drive Sync](#privacy--opt-in-icloud-drive-sync)
- [MLX Performance & Reproducible Benchmarks](#mlx-performance--reproducible-benchmarks)
- [Build, Test & Verify](#build-test--verify)
- [Documentation & License](#documentation--license)

---

## Architecture Overview

```mermaid
flowchart LR
  UI["SwiftUI App Shell (macOS & iOS 27.0+)"] --> Coord["AppCoordinator & Settings (9 Categories)"]
  Coord --> Chat["LocalChatViewModel & Transcript"]
  Chat --> Engine["LocalChatEngine (Serialized MLX Actor)"]
  Engine --> MLX["mlx-swift-lm (LLMModelFactory & VLMModelFactory)"]
  Chat --> Docs["DocumentWorkspaceStore (PDFKit, Vision OCR, BM25 + NL)"]
  Chat --> Skills["LocalSkillStore (Markdown Only, 12k Char Budget)"]
  Chat --> MCP["LocalMCPClientService (127.0.0.1, Per-Call Approval)"]
  UI --> Hub["ModelCenterService (HubCache, Byte-Weighted Progress)"]
  Coord --> Cloud["iCloudConversationSyncService (Opt-In Drive Container)"]
  Engine --> API["LocalAPIServer (127.0.0.1 Loopback, Keychain Auth)"]
```

---

## Workspace Walkthrough

### 1. Model-Independent Conversations & Lazy Lifecycle

Saved conversations, message branches (`< 1 / 2 >`), attachments, pinned flags, projects, and custom instructions load instantaneously without allocating Metal GPU memory when browsing history. Models activate on demand only when generating or regenerating a reply, with inline recovery banners whenever a referenced model is unloaded or not installed on the current device.

<div align="center">
  <img src="website/assets/preview-unloaded-conversation.png" alt="Unloaded Conversation view in Local MLX showing instant readable history and inline model status" width="840" />
</div>

- **Adaptive Multi-Platform Shell**: Resizable `NavigationSplitView` sidebar and toggleable `ChatInspectorView` on macOS and iPadOS; compact `TabView`, drawer sheet, and touch-sized controls on iPhone.
- **16 Interactive Slash Commands**: `/offthink`, `/onthink`, `/new`, `/clear`, `/model`, `/discover`, `/bench`, `/unload`, `/system`, `/skill`, `/temp`, `/profile` (`auto`, `energy`, `balanced`, `max`, `low`), `/keepalive`, `/export`, `/inspector`, and `/help`.
- **Reusable Prompts & Exports**: Saved prompts fill in `{selection}` (the message field), `{clipboard}` and `{date}`. A reply or a whole chat exports to PDF, Word or Markdown.
- **Web Search**: Off until you turn it on. DuckDuckGo needs no account; a SearXNG server or a Brave Search or Tavily key can replace it. The model can be allowed to decide when to search, and each source says whether its page was read. For a follow-up question, the loaded model writes the search words on device.
- **Projects**: A project keeps its own instructions, default skills and document workspace, with a one-click new chat.
- **Long Chats**: When a chat no longer fits in the model, its older messages are summarized for the model on device; the transcript stays whole.
- **Text From Other Apps**: Summarize, rewrite or translate a selection from the macOS Services menu or the iOS share sheet.
- **On-Device Speech & Apple Ecosystem**: Dictate prompts offline (`OnDeviceSpeechInput`), listen to responses (`ResponseSpeechPlaybackControls`), resume active chats via **Handoff**, search history via **CoreSpotlight**, and monitor active runs from **WidgetKit** widgets and **Live Activities** (`LocalMLXWidgets`).

---

### 2. Hugging Face Catalog & Byte-Weighted Downloads

Browse and filter MLX-compatible repositories by architecture, quantization format, parameter count, and device RAM headroom before downloading.

<div align="center">
  <img src="website/assets/preview-model-catalog.png" alt="Model Catalog row displaying size, RAM fit estimate, speed estimate, and active file progress" width="840" />
</div>

- **Sub-1% Precision & Smooth ETA**: Byte-weighted transfer aggregation displays fractional progress below `1%` (`0.3% · 15.9 MB / 4.62 GB`) instead of showing `0%`, paired with smoothed transfer speed, `HubCache` cancel/retry support, and discrete download stages (`Preparing`, `Resolving Files`, `Downloading`, `Verifying`, `Installing`).

<div align="center">
  <img src="website/assets/preview-download-progress.png" alt="Download Progress Stages comparing early fractional percentage and multi-shard safetensors download" width="840" />
</div>

> [!IMPORTANT]
> Pre-download checks verify Hugging Face metadata (`config.json`, tokenizer, and `.safetensors` weights) and present hardware RAM fit strictly as planning estimates. Local MLX never claims a model is loadable until MLX loads it on-device.

---

### 3. Apple Silicon MLX Engine & Swift Charts Telemetry

Run live **Swift Charts** telemetry alongside every session and inspect exact decode, prefill, latency, memory, and thermal metrics across hardware profiles.

<div align="center">
  <img src="website/assets/preview-telemetry.png" alt="Performance & Telemetry sheet showing Apple M5 Pro stats, live decode curve, unified memory breakdown, and Benchmark History" width="840" />
</div>

- **5 Adaptive Performance Profiles**: `Automatic`, `Energy Efficient`, `Balanced`, `Maximum Performance`, and `Low Memory`—resolving dynamically from physical memory (`ProcessInfo.processInfo.physicalMemory`), Metal working set limits, P-core count, thermal state (`Nominal`, `Fair`, `Serious`, `Critical`), and Low Power Mode.
- **Deterministic Benchmarking**: Run a single quick check or the full **5-Profile Suite** (`Decode (tok/s)`, `Prefill (tok/s)`, `TTFT (ms)`), compare historical runs by build mode (`Debug` vs `Release`) and cache state (`Warm` vs `Cold`), and export clean **JSON** or **CSV** reports.

---

### 4. Document Workspaces & On-Device Hybrid RAG

Group local PDFs, Markdown files, code, plain text, and images into persistent **Document Workspaces** backed by:
- **PDFKit** page extraction wrapped in `autoreleasepool` with cooperative task cancellation
- **Apple Vision** on-device OCR for scanned pages and images
- **Hybrid search**: BM25 word ranking fused with on-device `NLContextualEmbedding` over every passage, so a passage can be found without sharing a word with the question (only when the system model is already installed; nothing is downloaded), with a bounded vector cache and strict symlink rejection

Every extracted passage and vector stays strictly inside local app storage.

---

### 5. Native Skills Center (Zero Script Execution)

Augment prompts with **43 built-in skills** across **7 categories** (`Development`, `Writing`, `Research`, `Analysis`, `Planning`, `Productivity`, `Custom`), or import custom skills from single Markdown files, local folders, `.zip` archives, or GitHub URLs.

<div align="center">
  <img src="website/assets/preview-skills-center.png" alt="Skills Center listing built-in skills, category filters, estimated token budget, and Markdown instructions" width="840" />
</div>

- **Strict Budget Control**: Active skills share a **12,000-character (~3,000-token)** context budget cap.
- **Security Hardening**: ZIP archives are pre-scanned for symlinks, path traversal, **5 MiB** total size, and **60** max entries before extracting allowed reference files (`.md`, `.markdown`, `.txt`, `.json`, `.yaml`, `.yml`). GitHub imports block HTTP redirects and cap files at **512 KB**. Executable scripts are surfaced as ignored and **never executed** ([docs/SKILLS.md](docs/SKILLS.md)).

---

### 6. MCP Integrations & Native Apple Tools

Connect local tools through the **Model Context Protocol (MCP)** with strict sandboxing:
- **3 Native On-Device Capabilities**: `PDFKit & Vision OCR`, `Document Workspaces`, and `Speech Input`.
- **3 Disabled-by-Default Presets**: loopback bridges to servers you run yourself on this device.
- **Loopback Only**: HTTP/SSE bridges are limited to `127.0.0.1`, `localhost`, or `[::1]` with redirects blocked and responses capped at **2 MB**. Every tool call needs **Allow Once** or **Decline** in chat.
- **Command Servers**: releases do not start `npx` or `uvx` servers. They download and run code, which App Store rules 2.4.5 and 2.5.2 forbid. The code remains behind the `LOCALMLX_COMMAND_SERVERS` compilation condition for builds you sign yourself; the Python presets still fail inside the sandbox.

---

### 7. Loopback Local API Server

Expose loaded models to local editors, CLIs, and scripts over an OpenAI-compatible HTTP/1.1 interface (`127.0.0.1` loopback only):
- Configurable port (`1–65535`) with optional persistent **Apple Keychain** Bearer token authentication
- Sliding-window **30 requests/minute** rate limit, single-flight turn serialization, and **300-second** request timeout

---

## Privacy & Opt-In iCloud Drive Sync

Local MLX operates offline for inference and document analysis. Web search is opt-in: search words go to the provider you choose. iCloud Drive synchronization (`iCloud.com.theonoel.LocalMLX`) is **opt-in** and strictly limited to text metadata and transcripts:

| Category | Opt-In iCloud Drive Sync | Strictly On-Device Only |
|---|---|---|
| Conversations, branches, titles, pinned flags & project labels | Synced when enabled | — |
| 90-day deletion tombstones & non-destructive conflict copies | Synced when enabled | — |
| Custom system prompts | Synced when enabled | — |
| MLX model weights & Hugging Face caches | Never synced | Local app / HF cache |
| Document Workspaces, OCR text & SHA-256 embeddings | Never synced | Local app container |
| Local API Bearer tokens (Keychain) & MCP configs/secrets | Never synced | Local Keychain / disk |
| Prompts during inference, speech recognition & OCR | Never transmitted | Apple Silicon Neural Engine / GPU |
| Search provider API keys (Keychain) | Never synced | Local Keychain |

Both app and widget targets ship `PrivacyInfo.xcprivacy` manifests declaring zero user tracking (`NSPrivacyTracking = false`) and `ITSAppUsesNonExemptEncryption = NO`. Complete details live in [SECURITY.md](SECURITY.md) and the [Privacy Policy](website/privacy.html).

---

## MLX Performance & Reproducible Benchmarks

Local MLX cleanly separates **controlled Debug (`-Onone`) harness runs** from **Release (`-O`) execution**:

| Model (`4-bit`) | Condition & Build | Decode Throughput | Prefill / Latency | Peak Metal Memory |
|---|---|---|---|---|
| `mlx-community/Qwen3-0.6B-4bit` | Controlled Test Harness · Debug (`-Onone`) · Balanced (3 runs, 61→43 tok, seed 42) | **27.7 tok/s** median | `684.1 tok/s` · `92.4 ms` TTFT | `665.7 MB` |
| `mlx-community/Qwen3-0.6B-4bit` | Controlled Test Harness · Debug (`-Onone`) · Max Perf (3 runs, 61→43 tok, seed 42) | **28.4 tok/s** (`28.8` peak) | `763.0 tok/s` · `82.0 ms` TTFT | `680.7 MB` |
| `mlx-community/Qwen3-0.6B-4bit` | User-Observed Release App (`-O`) · Sustained 1,024 tok (Thinking On) | **~150.2 tok/s** (observed) | `54.9 tok/s` · `0.94 s` visible | `477.4 MB` |
| `mlx-community/Qwen3-8B-4bit` | User-Observed Release App (`-O`) · Sustained 1,024 tok (Thinking On) | **~48.5 tok/s** (observed) | `227.9 tok/s` · `1.04 s` visible | `4.55 GB` |

*Measured on an Apple M5 Pro (24 GB Unified Memory). Switch the active scheme's Run build configuration to `Release` (`-O`) for full MLX GPU throughput. Full methodology and sandbox CLI commands are documented in [docs/BENCHMARKS.md](docs/BENCHMARKS.md).*

---

## Build, Test & Verify

### Requirements
- Apple Silicon Mac with **macOS 27.0+** and **Xcode 27.3** (`Swift 6.0`, iOS deployment target **27.0+**).
- Note on Xcode Project Configuration: when building signed App Store archives locally in Xcode, verify that **Embed Foundation Extensions** includes `LocalMLXWidgets.appex` and that your Apple Developer App ID (`com.theonoel.LocalMLX`) has iCloud container `iCloud.com.theonoel.LocalMLX` enabled.

### Run macOS Tests (460 Swift Testing cases)

```sh
xcodebuild test \
  -project "Local MLX.xcodeproj" \
  -scheme "Local MLX" \
  -destination "platform=macOS" \
  -configuration Debug \
  CODE_SIGNING_ALLOWED=NO
```

### Build iOS Simulator Target (Release)

```sh
xcodebuild build \
  -project "Local MLX.xcodeproj" \
  -scheme "Local MLX" \
  -configuration Release \
  -destination "generic/platform=iOS Simulator" \
  CODE_SIGNING_ALLOWED=NO
```

### Verify Localization & Static Website Locally

```sh
python3 -c '
import json, pathlib
for cat in ["Local MLX/Localizable.xcstrings", "LocalMLXWidgets/Localizable.xcstrings"]:
    data = json.loads(pathlib.Path(cat).read_text())
    missing = [k for k, v in data["strings"].items() if k and not v.get("localizations", {}).get("fr", {}).get("stringUnit", {}).get("value", "").strip()]
    assert not missing, f"{cat}: {missing}"
    print(f"OK {cat}: {len(data[\"strings\"])} keys, 0 missing FR")
'
```

---

## Documentation & License

- **Skills Specification**: [docs/SKILLS.md](docs/SKILLS.md)
- **Benchmark Methodology**: [docs/BENCHMARKS.md](docs/BENCHMARKS.md)
- **Security & Privacy Policy**: [SECURITY.md](SECURITY.md) & [website/privacy.html](website/privacy.html)
- **Contributing Guide**: [CONTRIBUTING.md](CONTRIBUTING.md)
- **Changelog**: [CHANGELOG.md](CHANGELOG.md)

Released under the [MIT License](LICENSE) · Created by Théo Noël (`@MrFlappy0`).
