---
paths:
  - "**/*.swift"
  - "**/Package.swift"
---
# Swift / Apple
- Swift 6 strict concurrency ; `@MainActor` pour l'UI ; `Sendable` explicite.
- Tests : Swift Testing (`@Test`, `#expect`) ; XCTest seulement si imposé.
- SwiftUI : API natives récentes, `@Observable`, pas de wrappers inutiles.
- Skills : swift-concurrency, swiftui-expert-skill, swift-testing-expert, xcode-compilation-analyzer, apple-hig-ui.
- Build et tests : MCP `xcode` (`BuildProject`, `RunSomeTests`, `GetBuildLog`), charge-le avec ToolSearch d'abord. `xcodebuild` en CLI seulement si le MCP échoue.
- Erreurs de compilation : `XcodeRefreshCodeIssuesInFile` sur le fichier modifié avant de conclure.
- Navigation : outil `LSP` (swift-lsp) plutôt que de relire les fichiers.
- Doute sur une API : `DocumentationSearch` (doc Apple) ou Context7, jamais la mémoire seule.
