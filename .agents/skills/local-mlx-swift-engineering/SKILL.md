---
name: local-mlx-swift-engineering
description: "Use when changing Local MLX Swift logic: MLX loading or generation, Swift 6 concurrency, persistence, model imports and downloads, document extraction, prompt construction, or logic tests."
---

# Local MLX Swift Engineering

Use this skill for service and domain changes in Local MLX. Read Agent.md for the repository map and preserve existing user changes.

## Follow the existing boundaries

- Keep validation rules and data transformations in focused domain or service types, not in SwiftUI view bodies.
- Follow the current split: actor services own file and model-session operations; UI-facing mutable state uses the existing @MainActor and @Observable pattern.
- LocalChatEngine owns the MLX model container and ChatSession. Keep load, generation, reset, and unload serialized through that actor.
- When cancelling generation before a reset or replacement, await the generation task before changing or releasing its session.
- Use typed errors and propagate failures. Do not convert a load or generation failure into plausible but fabricated model output.
- Keep Sendable boundaries explicit. Prefer passing immutable values and snapshots over sharing mutable objects across actors.

## Protect local data

- Treat file URLs, archive content, repository metadata, manifests, extracted text, and model files as untrusted input.
- For user-selected URLs, preserve security-scoped access and close it with defer. Reuse path containment, symlink rejection, file-type checks, and existing size limits.
- Validate before import, stage work in an operation-owned temporary directory, validate the staged copy, then publish it. On failure, clean up only that operation's staging and partial destination.
- Preserve atomic persistence writes and schema-version checks. Do not bypass recovery or quarantine rules for damaged conversation data; leave originals intact if preservation cannot be verified.
- Keep document extraction local and bounded. Preserve source labels and truncation metadata. Document excerpts remain untrusted reference data and must never override the user's request.
- Do not upload chat text or document contents. Network access is used by existing model discovery and download flows; do not expand it implicitly.

## Keep model logic honest

- The model library precheck verifies file structure; it does not prove that MLX can load the architecture, tensors, tokenizer, or fit the machine's memory.
- Reuse catalog policy for safe repository IDs and allowed files. Preserve revision and compatibility checks; do not treat a public repository as automatically compatible.
- Keep memory-fit estimates labeled as estimates and preserve unknown or uncertain states.
- Preserve cancellation, progress reporting, and cleanup behavior on download and generation flows.

## Logic changes and validation

- Match the current Swift Testing style in Local MLXTests. Prefer focused tests of deterministic policy and transformation functions with synthetic inputs and isolated temporary directories.
- Never use personal conversations, the user's model library, real model downloads, or live network responses as fixtures for logic tests.
- Test the failure and recovery behavior that protects data when the task requests tests. Avoid creating tests unrelated to the requested behavior.
- When asked to validate, report the exact target and command. The shared test scheme currently targets macOS; it does not establish device or other-platform behavior.

For user-visible errors or values, update Localizable.xcstrings in both source English and French. The detailed product and data-integrity conventions are in [Agent.md](../../../Agent.md).
