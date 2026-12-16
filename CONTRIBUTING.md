# Contributing to Local MLX

Thank you for contributing to **Local MLX**! Before opening a pull request, please read this guide together with [Agent.md](Agent.md) and [SECURITY.md](SECURITY.md).

---

## Requirements

- **Apple Silicon Mac**
- **Xcode 27.2+** (macOS 27.2 and iOS 27.2 SDKs)
- **Swift 6** (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES`)

---

## Project Conventions

1. **Language & Localization**:
   - Swift symbols, documentation, default UI strings, and repository files are written in **professional English** (`interfaceLanguage = "en"`).
   - Add any new or changed user-facing copy to `Local MLX/Localizable.xcstrings` in English (source key) while preserving existing valid French translations.
2. **Concurrency & Architecture**:
   - Isolate disk persistence, MLX model containers, document indexing, and network clients inside actors (`LocalChatEngine`, `LocalConversationStore`, `LocalSkillStore`, `LocalDocumentWorkspaceStore`, `ModelLibraryRepository`).
   - Keep pure `Codable`/`Sendable` domain models `nonisolated` and keep all I/O and validation out of SwiftUI view `body` blocks.
   - Preserve conversation history availability even when no model is loaded or installed.
3. **Privacy & Untrusted Input**:
   - Never transmit prompts, transcripts, documents, or user skills to external services without an explicit opt-in user action for a dedicated feature.
   - Never download or load multi-gigabyte models automatically during tests, previews, or conversation selection.
   - Treat model manifests, external repositories, `.zip` archives, imported `SKILL.md` packs, RAG document chunks, and MCP tool outputs as untrusted inputs.
   - Never commit personal paths, API keys, tokens, signing certificates, or user conversation files.
4. **Testing & Benchmarks**:
   - Write deterministic tests with **Swift Testing** inside `Local MLXTests/` using isolated temporary directories (`FileManager.default.temporaryDirectory`).
   - Do not run live network downloads inside unit tests.
   - Follow [docs/BENCHMARKS.md](docs/BENCHMARKS.md) when submitting performance numbers and always distinguish Debug (`-Onone`) from Release (`-O`).

---

## Local Verification Before Opening a Pull Request

```bash
# Run macOS Swift Testing suite
xcodebuild -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "platform=macOS" test

# Verify macOS Release build
xcodebuild -project "Local MLX.xcodeproj" -scheme "Local MLX" -configuration Release -destination "platform=macOS" build

# Verify iOS Simulator Release build
xcodebuild -project "Local MLX.xcodeproj" -scheme "Local MLX" -configuration Release -destination "generic/platform=iOS Simulator" CODE_SIGNING_ALLOWED=NO build

# Check patch formatting
git diff --check
```
