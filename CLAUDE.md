# Local MLX — instructions Claude

## Règles de travail
- Lire `Agent.md` (contexte produit) avant tout changement non trivial. Le code Swift et la configuration Xcode restent la référence.
- Préserver toutes les modifications non commitées. Ne rien revert, nettoyer ni réécrire hors de la tâche.
- UI, chaînes source et documentation en anglais professionnel, en gardant les traductions françaises valides de `Localizable.xcstrings`. Préserver l'inférence locale, la confidentialité des fichiers et l'intégrité de l'historique et des modèles.
- Logique Swift et MLX : skill `local-mlx-swift-engineering`. Interface : `local-mlx-interface-design` et `swiftui-expert-skill`.
- Périmètre demandé, plus les corrections voisines réversibles. Commits locaux sur la branche de travail une fois le lot vérifié (fichiers du lot seulement). Pas de push, tag, déploiement, release ni changement de compte sans demande.
- Ne jamais s'arrêter pour demander un choix : prendre l'option la plus simple, la noter dans le bilan, avancer.
- Validation : lancer la vérification la plus ciblée, puis rapporter les résultats exacts et les contrôles non exécutés.

## Commandes
- Tests (cible rapide) : MCP `xcode` → `RunSomeTests` ; complet : `xcodebuild test -scheme "Local MLX" -destination "platform=macOS"`.
- Build : MCP `xcode` → `BuildProject` (schéma `Local MLX`). iOS : `xcodebuild build -scheme "Local MLX" -destination "generic/platform=iOS Simulator"`.
- Si le MCP `xcode` ne répond pas ou reste bloqué (souvent un build déjà ouvert dans Xcode) : ne pas attendre. Utiliser `xcodebuild test -scheme "Local MLX" -destination "platform=macOS"` (ou la commande build ci-dessus). Si la sortie contient « database is locked », Xcode construit encore : il faut arrêter son build (Cmd+.) avant de relancer.
- Économie de temps Xcode : ne pas lancer de build ni de tests après chaque modification. Vérifier d'abord avec `XcodeRefreshCodeIssuesInFile` sur les fichiers touchés. Lancer un build ou les tests une fois par lot de changements, pas à chaque petite étape.
- Pendant un lot : interdit de lancer `xcodebuild` en CLI, et interdit de mettre un build ou des tests dans la même commande qu'un commit. Un build ou des tests par lot, en fin de lot, via MCP (`BuildProject`, `RunSomeTests`). Une commande qui dépasse 2 minutes ou qui se répète : arrête-la et note-le au lieu de relancer.
- Anti-boucle : Mac verrouillé, MCP muet ou « database is locked » : 2 essais maximum, puis `STATUT: BLOQUÉ` dans `docs/redesign-log.md` avec la raison et la commande exacte, puis passer aux étapes qui ne dépendent pas de l'outil. Ne pas relancer sans changement de code.
- Symboles et définitions : outil `LSP` (swift-lsp). Pas de relecture de fichiers entiers.
- Sous-agents : 2 par défaut, 3 maximum. `repo-explorer` (haiku) pour explorer, `swift-reviewer` (sonnet) pour revoir un diff, `build-fixer` (sonnet) pour un build cassé. Jamais deux agents qui écrivent dans les mêmes fichiers Swift.

## Contexte à charger seulement si besoin
- Produit, écrans, architecture : `Agent.md`. Ne pas le charger pour une petite correction.
- Skills projet : `.claude/skills/`.
- Site web : `website/` est la seule source, dans ce repo. Pas de repo de site séparé. Suivre la section « Site web » du CLAUDE.md global.

## Ne pas toucher
- `xcuserdata/` : état Xcode local, déjà modifié dans git.
- `graphify-out/`, `.serena/cache/`, `.build/`, `DerivedData/`.
