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
- Après une modification : `XcodeRefreshCodeIssuesInFile` sur le fichier. `BuildProject` seulement en fin de lot, jamais après chaque modification.
- Pendant un lot : interdit de lancer `xcodebuild` en CLI, et interdit de mettre un build ou des tests dans la même commande qu'un commit. Un build ou des tests par lot, en fin de lot, via MCP (`BuildProject`, `RunSomeTests`). Une commande qui dépasse 2 minutes ou qui se répète : arrête-la et note-le au lieu de relancer.
- Interface en anglais, textes existants en français conservés (`Localizable.xcstrings`).
