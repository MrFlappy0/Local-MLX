# Checklist : finir la refonte Local MLX

Branche `redesign`. Pas de push, pas de merge, pas de tag. Pas de sous-agent. Pas de `xcodebuild` en CLI. Lis `CLAUDE.md` puis la dernière ligne STATUT de `docs/redesign-log.md`.

Interdit : génération, chargement et déchargement des modèles, serveur API local, MCP, widgets, Live Activity.

Une étape à la fois. Commit local après chaque étape, fichiers de l'étape seulement.

1. **Aperçu.** `RenderPreview` exige un schéma Debug, et le schéma `Local MLX` est en Release. Crée un schéma partagé `Local MLX Preview` (Run = Debug) et ne touche pas à `Local MLX`. Rends `ChatInspectorView`, `KeyboardShortcutsView` et la feuille « Assign Project », en clair et en sombre. Corrige les défauts visibles, deux cycles maximum.
   Si le rendu échoue deux fois : `BLOQUÉ` avec la commande exacte, puis étape suivante.
2. **Lot J (inspecteur).** Valide le rendu de l'inspecteur fait à l'étape 1. Pas de refonte supplémentaire.
3. **Lot O (accessibilité et langues).** Dynamic Type sur les contrôles principaux, libellés VoiceOver, contraste AA. Localisation FR et EN : aucune clé manquante dans `Localizable.xcstrings`.
4. **Lot N (comparaison).** Vérifie la comparaison et la fiche modèle existantes. La file de téléchargements reste « à valider » : ne touche pas au service de téléchargement.
5. **Fin de lot.** Une seule fois : `BuildProject` macOS, `BuildProject` iOS Simulator, puis `RunAllTests`. Relis ton propre diff : `@MainActor`, rétentions, performances SwiftUI. Corrige ce qui est Critique ou Important.
6. **Log.** Dans `docs/redesign-log.md`, écris `STATUT: TERMINÉ` seulement si les étapes 1 à 5 sont faites ou sautées avec raison, si la relecture n'a plus de Critique ou Important, et si les builds et les tests sont verts. Sinon `STATUT: BLOQUÉ` avec la raison et la commande exacte.

Déblocages : `RenderPreview` refuse Release (étape 1). « database is locked » : Cmd+. dans Xcode, relance une fois. Commande de plus de 2 minutes : arrête-la.

Ne committe jamais `xcuserdata/`, `graphify-out/`, `.serena/`, DerivedData, `.build`.

Bilan final, en français et court : fait, vérifié, non vérifié, bloqué (commande exacte), choix pris.
