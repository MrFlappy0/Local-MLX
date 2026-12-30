# Local MLX: facts and commands

## Facts
- `Local MLX.xcodeproj`; schemes `Local MLX`, `Local MLX Preview`. Targets macOS 27 and iOS/iPadOS 27, no visionOS.
- Swift 6 with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`: add `nonisolated` or a `Task` only when needed; explicit `Sendable`.
- On-device MLX inference. `website/`: single source of the site.

## Commands
- Build and tests: xcode MCP first (`BuildProject`, `RunSomeTests`, `RunAllTests`; iOS: `XcodeSwitchRunDestination` to a simulator, then `BuildProject`).
- MCP silent or "database is locked": stop the Xcode build (Cmd+.), retry once, then use `XCODE_CLI_FALLBACK=1 xcodebuild` and say so (scheme `Local MLX`; test: `-destination "platform=macOS"`, iOS build: `-destination "generic/platform=iOS Simulator"`).
- Site preview: `python3 -m http.server 8765 --bind 127.0.0.1 --directory website`.
