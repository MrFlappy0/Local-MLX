# Local MLX — instructions Claude

@AGENTS.md

## Commandes
- Tests (cible rapide) : MCP `xcode` → `RunSomeTests` ; complet : `xcodebuild test -scheme "Local MLX" -destination "platform=macOS"`.
- Build : MCP `xcode` → `BuildProject` (schéma `Local MLX`). iOS : `xcodebuild build -scheme "Local MLX" -destination "generic/platform=iOS Simulator"`.
- Symboles et définitions : outil `LSP` (swift-lsp). Pas de relecture de fichiers entiers.

## Contexte à charger seulement si besoin
- Produit, écrans, architecture : `Agent.md` (5 Ko). Ne pas le charger pour une petite correction.
- Skills projet : `.claude/skills/` (liés à `.agents/skills/`).

## Ne pas toucher
- `xcuserdata/` : état Xcode local, déjà modifié dans git.
- `graphify-out/`, `.serena/cache/`, `.build/`, `DerivedData/`.
