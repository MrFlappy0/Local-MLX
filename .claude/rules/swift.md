---
paths:
  - "**/*.swift"
---
# Swift — Local MLX
- Swift 6, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` : le code est isolé au MainActor par défaut. Ajouter `nonisolated` ou une `Task` seulement si nécessaire. `Sendable` explicite.
- Cibles : macOS 27 et iOS/iPadOS 27. Pas de visionOS.
- Logique MLX, persistance, imports, extraction de documents : skill `local-mlx-swift-engineering`.
- Interface : skill `local-mlx-interface-design` ; SwiftUI général : `swiftui-expert-skill`.
- Tests : Swift Testing (`@Test`, `#expect`). XCTest seulement si imposé.
- Après une modification : `XcodeRefreshCodeIssuesInFile` sur le fichier, puis `BuildProject`.
- Interface en anglais, textes existants en français conservés (`Localizable.xcstrings`).
