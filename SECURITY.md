# Security Policy & Privacy Guarantees

Local MLX is built for local-first AI execution on Apple Silicon. Inference, retrieval, speech input, and document parsing stay on your device.

## Core Security & Privacy Boundaries

1. **On-Device Inference & Document Processing**
   - MLX model execution (`LLMModelFactory`, `VLMModelFactory`), Metal memory management, PDFKit extraction, Vision OCR, BM25 + `NaturalLanguage` document retrieval, and on-device Speech recognition run locally.
   - Conversation text, system prompts, attached images, and Document Workspaces are never sent to telemetry, analytics, or third-party inference APIs.
   - Network traffic occurs only for user-initiated Hugging Face model catalog searches/downloads, explicit GitHub raw Markdown skill imports, user-configured local MCP loopback bridges (`127.0.0.1` / `localhost` / `[::1]`), optional Apple iCloud Drive synchronization when explicitly enabled, and web search when explicitly turned on (DuckDuckGo or Wikipedia, or the user's SearXNG server, Brave Search or Tavily key, plus the pages that are read).

2. **Opt-In Private iCloud Drive Sync (`iCloud.com.theonoel.LocalMLX`)**
   - Sync is opt-in (disabled until enabled by the user) and uses Apple's private iCloud Drive ubiquity container `iCloud.com.theonoel.LocalMLX`.
   - **What syncs when enabled**: conversations, message branches, titles, pinned flags, project labels, 90-day deletion tombstones, non-destructive conflict copies, and custom system prompts.
   - **What never syncs**: MLX model weights, Hugging Face download caches, Document Workspaces and embedding caches, Local API Bearer tokens, MCP server configurations and credentials, and active GPU/Metal state.

3. **Skills Security Model (`LocalSkillStore`)**
   - Skills inject structured Markdown instructions into the system prompt within a **12,000-character (~3,000-token)** budget ceiling.
   - **Zero script execution**: imported `.sh`, `.py`, `.js`, or other executable files are detected, flagged as ignored, excluded from imports, and never executed.
   - Archive imports pre-scan ZIP contents with strict bounds (maximum file size and entry limits, symlink rejection, and path-traversal checks) before extracting allowed text/reference formats (`.md`, `.markdown`, `.txt`, `.json`, `.yaml`, `.yml`).
   - GitHub skill imports block HTTP redirects, enforce a **512 KB** per-file limit, and parse Markdown solely for user preview prior to saving.
   - See [docs/SKILLS.md](docs/SKILLS.md) for the complete specification.

4. **MCP & Loopback Integrations (`LocalMCPClientService`)**
   - All **21** built-in MCP server presets start **disabled by default**.
   - Environment variable values given to a server are kept in the Keychain, never written to configurations or exports, and redacted from server errors; names that could hijack the process (`PATH`, `DYLD_*`, `NODE_OPTIONS`…) are refused.
   - On macOS, `stdio` subprocess execution is restricted to approved `npx` or `uvx` executables. On iOS/iPadOS, subprocess spawning is disabled.
   - HTTP/SSE transports across macOS and iOS are restricted strictly to `127.0.0.1`, `localhost`, or `[::1]` with HTTP redirects blocked and a **2 MB** response cap.
   - Tool outputs are treated as untrusted data, and every tool call requires explicit one-time user approval (`Allow Once` or `Decline`).

5. **Local OpenAI-Compatible API (`127.0.0.1`)**
   - Binds strictly to loopback `127.0.0.1` on a user-configured port (`1–65535`).
   - Supports Bearer token authentication backed by the Apple Keychain (`Keychain` service), enforces a **30 requests/minute** sliding-window rate limit, serializes active generation (`1` turn at a time), and enforces a **300-second** request turn timeout.

6. **Privacy Manifests & App Sandbox**
   - Both app (`Local MLX/PrivacyInfo.xcprivacy`) and widget (`LocalMLXWidgets/PrivacyInfo.xcprivacy`) targets declare zero tracking (`NSPrivacyTracking = false`) and required-reason API usage (`FileTimestamp`, `UserDefaults`, `DiskSpace`, `SystemBootTime`).
   - App Sandbox entitlements are scoped separately for macOS (`Local MLX/Local MLX.entitlements`) and iOS (`Local MLX/Local MLX-iOS.entitlements`), sharing App Group `group.com.theonoel.LocalMLX` with the WidgetKit / Live Activity extension.

## Reporting a Vulnerability

If you discover a security or privacy vulnerability in Local MLX:

1. Avoid opening a public issue containing exploit details or sensitive user data.
2. Open a GitHub Security Advisory on [MrFlappy0/Local-MLX](https://github.com/MrFlappy0/Local-MLX/security/advisories) or contact the maintainer (`@MrFlappy0`).
3. Include minimal reproduction steps, affected commit/target (macOS or iOS), and impact summary.
