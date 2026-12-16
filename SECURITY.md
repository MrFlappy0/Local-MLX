# Security & Privacy Policy — Local MLX

## Privacy & Security Model

Local MLX is engineered to run Large Language Models and Vision-Language Models locally on Apple Silicon while strictly minimizing network and execution surfaces:

- **On-Device Inference**: Prompts, reasoning traces, completions, and hardware telemetry execute locally via `mlx-swift` and `mlx-swift-lm`.
- **Documents & Local RAG**: PDF (`PDFKit`), image OCR (`Vision`), Markdown, text, and CSV extraction runs completely on-device. Retrieved chunks are framed strictly as untrusted reference content.
- **Explicit Network Boundaries**:
  - Hugging Face Hub discovery and model downloads occur only on explicit user action.
  - Opt-in iCloud Drive conversation sync is disabled by default and syncs only conversations, branches, titles, projects, pinned flags, and custom prompt presets. Model weights, Metal/KV caches, API keys, MCP secrets, and local source documents never leave the device.
- **Imported Skills (`SKILL.md` / Folders / `.zip` / GitHub)**:
  - Imported skills stay local by default and act strictly as bounded prompt instructions.
  - `.zip` archives are inspected prior to extraction to reject path traversal (`..`), symlinks, oversized payloads (`> 15 MB`), and excessive entry counts (`> 64`).
  - Bundled executable scripts (`.sh`, `.py`, `.js`, etc.) are never executed and never grant shell, filesystem, network, or MCP permissions.
- **MCP Integrations & Local API (`LocalAPIServer`)**:
  - Both start disabled by default.
  - The Local API binds strictly to IPv4 loopback (`127.0.0.1`), enforces constant-time Bearer token validation, limits header (`16 KB`) and body (`1 MB`) sizes, permits one completion at a time and 30 completions per minute, stops an unfinished generation stream after five minutes, and never writes API calls to user chat history.
  - MCP HTTP transports are restricted to loopback (`127.0.0.1` / `localhost`) with `3xx` redirects blocked. Every MCP tool call requires one-time user approval because server-provided read-only annotations are unverified. Stdio launches accept only `npx` and `uvx`; request timeouts terminate the subprocess. Configuration exports redact secret-like tokens by default and always import disabled.
- **Model Imports & History Integrity**: Model imports validate against symlinks, path escapes, and missing shard manifests; corrupted JSON stores are quarantined prior to recovery.

---

## Reporting a Vulnerability

If you discover a security vulnerability, data leak, archive traversal, or sandbox escape:

1. **Do not open a public GitHub issue** with exploit details.
2. Report privately via **GitHub Security Advisories** on `MrFlappy0/Local-MLX` or email **LocalMLX@mrflappy.com**.
3. Include reproduction steps, affected macOS/iOS versions, and estimated impact.
