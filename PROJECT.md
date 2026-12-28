# Local MLX: facts and commands

## Facts
- `Local MLX.xcodeproj`; schemes `Local MLX`, `Local MLX Preview`. Targets macOS 27 and iOS/iPadOS 27, no visionOS.
- Swift 6 with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`: add `nonisolated` or a `Task` only when needed; explicit `Sendable`.
- On-device MLX inference. `website/`: single source of the site.

## Commands
- Build: xcode MCP `BuildProject` (scheme `Local MLX`). iOS: `xcodebuild build -scheme "Local MLX" -destination "generic/platform=iOS Simulator"`.
- Tests (Swift Testing): `RunSomeTests`; full: `xcodebuild test -scheme "Local MLX" -destination "platform=macOS"`.
- Silent xcode MCP or "database is locked": stop the Xcode build (Cmd+.), retry once, then use the CLI above.
- Site preview: `python3 -m http.server 8765 --bind 127.0.0.1 --directory website`.
