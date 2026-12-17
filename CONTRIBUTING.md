# Contributing to Local MLX

Thank you for helping improve **Local MLX**, a native Apple Silicon SwiftUI client for local MLX LLM and VLM inference on macOS and iOS/iPadOS.

## Environment Requirements

- **Xcode**: `27.3` (Swift `6.0` strict concurrency enabled: `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`, `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES`)
- **Deployment Targets**:
  - **macOS 27.0+** (Apple Silicon)
  - **iOS / iPadOS 27.0+** (`SUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD = NO`; visionOS is intentionally not targeted)
- **Scheme**: `Local MLX` (`Local MLX.xcodeproj`)

## Coding & UI Standards

1. **Swift 6 Concurrency & MLX Serialization**
   - Respect `@MainActor` UI boundaries and keep heavy file extraction, OCR, embedding calculations, and archive scanning off the main actor.
   - Maintain single-flight serialization, cancellation handling, and bounded `HubCache` / Metal memory management in `LocalChatEngine` and `ModelCenterService`.
   - Use explicit framework imports (`ImageIO`, `CryptoKit`, `SwiftUI`, `Charts`, `WidgetKit`, etc.) required by member import visibility.

2. **Native Apple UI & Localization Parity**
   - Write all default source UI strings and comments in clear, professional English (`sourceLanguage: "en"`).
   - Every new or changed UI string must have a corresponding French translation (`"state": "translated"`) in `Local MLX/Localizable.xcstrings` (and `LocalMLXWidgets/Localizable.xcstrings` for widget/Live Activity text).
   - Inside SwiftUI views, prefer `LocalizedStringKey` or `localizedString(..., locale: locale)` instead of bare `String(localized:)` so the in-app English/French switcher updates immediately.
   - Keep layouts responsive across macOS resizable windows, iPad split views, and iPhone compact sheets/tabs with accessible labels and confirmation dialogs for destructive actions.

3. **Privacy & Security**
   - Never transmit prompts, documents, or workspace contents to external servers.
   - Keep all MCP server presets disabled by default, preserve explicit per-call user approval, and never allow automatic execution of imported Skill scripts.
   - Never promise MLX model loadability from Hugging Face metadata alone; label pre-checks and RAM budgets clearly as estimates.

## Local Build & Verification

### macOS Unit & Integration Tests (`138` `@Test` cases across `18` `@Suite`s)

```sh
xcodebuild test \
  -project "Local MLX.xcodeproj" \
  -scheme "Local MLX" \
  -destination "platform=macOS" \
  -configuration Debug \
  CODE_SIGNING_ALLOWED=NO
```

### iOS Simulator Build Check

```sh
xcodebuild build \
  -project "Local MLX.xcodeproj" \
  -scheme "Local MLX" \
  -configuration Release \
  -destination "generic/platform=iOS Simulator" \
  CODE_SIGNING_ALLOWED=NO
```

### Localization & Website Integrity Checks

Any PR touching UI copy, documentation, entitlements, or `website/` must pass:
- Valid JSON in `Local MLX/Localizable.xcstrings` and `LocalMLXWidgets/Localizable.xcstrings` with **0 missing or empty `fr` translations**.
- Valid local Markdown links across `README.md`, `SECURITY.md`, and `docs/*.md`.
- Valid local asset links across `website/*.html`, `website/styles.css`, and `website/app.js`.

For benchmark guidelines, see [docs/BENCHMARKS.md](docs/BENCHMARKS.md). For Skills format specifications, see [docs/SKILLS.md](docs/SKILLS.md).
