# Refonte premium de Local MLX — plan d'implémentation (v2)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Donner à Local MLX une interface premium, sobre et native (macOS, iPadOS, iPhone), avec un usage quotidien centré sur la conversation et les réglages avancés repliés, sans changer la logique métier.

**Architecture:** Le design system existe déjà (`Local MLX/LocalMLXTheme.swift`, `Local MLX/Views/Shared/LocalMLXComponents.swift`). La refonte s'appuie dessus : on complète les composants, puis on applique la grammaire à chaque écran réel. Chaque tâche compile seule et se termine par un commit.

**Tech Stack:** SwiftUI (Swift 6, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`), Swift Testing, Xcode 27.3, Swift Charts.

**Spec:** [docs/superpowers/specs/2026-12-19-refonte-premium-design.md](../specs/2026-12-19-refonte-premium-design.md)

**Révision v2 (2026-12-19)** : la v1 supposait une coque et des composants à créer. Le code réel (commit `64c2d6d`) a déjà : l'inspecteur replié par défaut (`AppCoordinator.isInspectorPresented = false`), le sélecteur de modèle et les pastilles d'état dans `Views/Chat/ChatHeaderView.swift`, les composants partagés (`LocalMLXPageHeader`, `LocalMLXInlineNotice`, `LocalMLXFilterChip`, `LocalMLXSectionHeader`, `LocalMLXStatusPill`, `LocalMLXMetricBadge`, `LocalMLXGlassGroup`), la décomposition de `SkillsCenterView` en `+Detail`, `+List`, `+Actions`, `SkillsCenterSheets`. La v2 ne refait que ce qui manque, avec les vrais chemins.

## Global Constraints

- macOS 27.0 et iOS / iPadOS 27.0 minimum ; pas de visionOS.
- Chaînes UI en anglais dans le code ; chaque chaîne nouvelle ou modifiée a une traduction `fr` `translated` dans `Local MLX/Localizable.xcstrings`. Réutiliser une clé existante quand elle existe (la génération de symboles refuse deux clés qui ne diffèrent que par la casse).
- Aucune modification de la logique de génération MLX, de la persistance, d'iCloud, de l'API locale, de MCP ou des confirmations existantes.
- Liquid Glass uniquement sur la couche de contrôle (`localMLXGlass`, `localMLXGlassButton`, `localMLXFloatingGlass`) ; le contenu reste sur `localMLXSurface`.
- Animations : passer par `LocalMLXTheme.Motion.resolved` (Réduire les animations).
- Dynamic Type, VoiceOver, raccourcis clavier macOS conservés (⌘N, ⌘K, ⌘1–7, ⌘I, ⌘L, ⇧⌘C, ⇧⌘T, ⇧⌘B, ⇧⌘M, ⇧⌘U, ⌘.).
- Pas de nouvelle dépendance.
- Le fichier `Local MLX.xcodeproj/xcuserdata/.../xcschememanagement.plist` n'est jamais ajouté aux commits.
- Build macOS et iOS Simulator avant chaque commit d'écran ; commit par tâche.
- Contrôle visuel : par `RenderPreview` (Xcode) quand une vue est isolable ; le reste est noté « à vérifier sur le Mac » dans le journal.

## Review Focus

1. Texte français long : aucune troncature qui cache l'action (libellés de pastilles et boutons).
2. Aucun modèle installé ou chargé : l'état vide propose une action claire.
3. Téléchargement interrompu : la pastille passe en erreur sans perdre la progression.
4. Réduire les animations : aucune transition du composeur ni de l'inspecteur.
5. Fenêtre à la largeur minimale (920 pt) : barre latérale et barre d'outils ne se chevauchent pas.

---

## Phase 1 — État du modèle dans la conversation

### Task 1: Mapping de l'état du modèle (logique testée)

**Files:**
- Modify: `Local MLX/Models/LocalModelState.swift`
- Modify: `Local MLXTests/LocalModelStateTests.swift`

**Interfaces:**
- Consumes: `LocalModelState` (commit `64c2d6d`).
- Produces: `static func resolve(selectedName: String?, isLoaded: Bool, isLoading: Bool, hasLoadError: Bool) -> LocalModelState` : renvoie `.none` sans nom ; `.loading` si `isLoading` ; `.failed` si `hasLoadError` ; `.ready` si `isLoaded` ; sinon `.none`... avec un nom mais non chargé : `.none` (le modèle n'est pas prêt).

- [ ] **Step 1: Tests** — ajouter `@Test` pour chaque branche (sans nom, chargement, erreur, prêt, nom sans chargement).
- [ ] **Step 2: RED** — `xcodebuild test ... -only-testing:"Local MLXTests/LocalModelStateTests"` échoue (membre absent).
- [ ] **Step 3: Implémenter `resolve`** — ordre : pas de nom → `.none` ; chargement → `.loading` ; erreur → `.failed` ; chargé → `.ready` ; sinon `.none`.
- [ ] **Step 4: GREEN** — même commande, PASS.
- [ ] **Step 5: Commit** — `Model state: resolve state from loader flags`.

### Task 2: Pastille d'état dans l'en-tête du chat

**Files:**
- Modify: `Local MLX/Views/Chat/ChatHeaderView.swift` (pastilles lignes ~288–305 : `Loading Model`, `Ready`, erreur)

**Interfaces:**
- Consumes: `LocalModelState.resolve` (Tâche 1), `LocalMLXModelStateBadge` (commit `64c2d6d`).
- Produces: aucune API publique.

- [ ] **Step 1: Lire le bloc des pastilles** et lister celles qui concernent le modèle (chargement, prêt, erreur) ; garder celles de benchmark, décharge, API locale et nouvelle conversation telles quelles.
- [ ] **Step 2: Remplacer les trois pastilles du modèle** par `LocalMLXModelStateBadge(state: LocalModelState.resolve(...))`.
- [ ] **Step 3: Build macOS + iOS Simulator**, puis `RenderPreview` de l'en-tête si possible.
- [ ] **Step 4: Commit** — `Chat header: model state badge`.

## Phase 2 — Navigation

### Task 3: Barre latérale macOS

**Files:**
- Modify: `Local MLX/ContentView.swift` (666 lignes ; `sidebar` et raccourcis)
- Read: `Local MLX/Platforms/macOS/MacOSRootView.swift` (19 lignes, simple wrapper)

**Interfaces:**
- Consumes: `AppSection` existant.
- Produces: aucune API publique.

- [ ] **Step 1: Relever l'ordre actuel des sections et les raccourcis** (`.keyboardShortcut` dans `ContentView.swift`).
- [ ] **Step 2: Réordonner** la barre latérale en : Nouvelle conversation, conversations récentes, Modèles, Découvrir, Documents, Skills, MCP, Comparer. Aucun raccourci ne change ; aucune section ne disparaît.
- [ ] **Step 3: Build macOS**, contrôle à 920 pt (à vérifier sur le Mac si `RenderPreview` ne suffit pas).
- [ ] **Step 4: Commit** — `Sidebar: order sections for daily use`.

### Task 4: Navigation iPhone

**Files:**
- Modify: `Local MLX/Platforms/iOS/IOSRootView.swift` (194 lignes)

**Interfaces:**
- Consumes: aucune.
- Produces: aucune.

- [ ] **Step 1: Relever les onglets actuels** et les feuilles modales (`Documents`, `Skills`, `Compare`).
- [ ] **Step 2: Ramener à quatre onglets** (Chat, Modèles, Historique, Réglages) ; `Documents`, `Skills`, `Compare` accessibles depuis Modèles ou Réglages.
- [ ] **Step 3: Build iOS Simulator**.
- [ ] **Step 4: Commit** — `iPhone: four-tab navigation`.

## Phase 3 — Chat et logique

### Task 5: Composeur et colonne centrale

**Files:**
- Modify: `Local MLX/Views/Chat/ChatComposerCard.swift` (600 lignes) — mise en page seulement
- Modify: `Local MLX/Views/ChatView.swift` (895 lignes) — largeur de colonne seulement
- Read: `Local MLX/Views/Chat/ChatTranscriptView.swift`

**Interfaces:**
- Consumes: `ChatStyle.columnWidth` (existant).
- Produces: aucune.

- [ ] **Step 1: Vérifier** que transcription et composeur partagent `ChatStyle.columnWidth`.
- [ ] **Step 2: Aligner** les largeurs et les marges manquantes.
- [ ] **Step 3: Build macOS + iOS**.
- [ ] **Step 4: Commit** — `Chat: aligned column and composer width`.

### Task 6: Nouvelle conversation garde le dernier modèle

**Files:**
- Modify: `Local MLX/Views/ChatToolbarRules.swift` (ou l'emplacement réel de `ChatToolbarRules`, à relever avec `grep -rn "enum ChatToolbarRules"`)
- Modify: `Local MLXTests/ChatToolbarRulesTests.swift`

**Interfaces:**
- Produces: `static func modelForNewConversation(lastUsed: ..., installed: ...)`.

- [ ] **Step 1: Vérifier si le comportement existe déjà** (chercher la logique de sélection du modèle à la création). Si oui : ruling, rien à faire.
- [ ] **Step 2: Sinon, test RED → implémentation → GREEN.**
- [ ] **Step 3: Commit** — `Chat: new conversation keeps last model`.

### Task 7: Palette ⌘K groupée

**Files:**
- Modify: `Local MLX/Views/CommandPaletteView.swift` (408 lignes)

- [ ] **Step 1: Lire la structure actuelle** des commandes et des catégories.
- [ ] **Step 2: Grouper** par catégorie (Conversation, Modèle, Génération, Avancé) sans retirer de commande.
- [ ] **Step 3: Chaînes fr** pour les nouveaux en-têtes.
- [ ] **Step 4: Commit** — `Command palette: grouped commands`.

## Phase 4 — Écrans (un commit par écran)

Chaque tâche : appliquer les composants existants, garder la logique, build macOS + iOS, commit.

### Task 8: Réglages — `Views/AppSettingsView.swift` (813 lignes)
- [ ] Sections en `LocalMLXSectionHeader` et cartes `localMLXSurface` ; Développeur (API locale, MCP) et Performance (benchmarks) en dernier.
- [ ] Commit — `Settings: consistent sections and developer group`.

### Task 9: Modèles et Découvrir — `Views/ModelLibraryView.swift` (590), `Views/ModelCenterView.swift` (746), `Views/Models/ModelCatalogRow.swift` (390)
- [ ] Lignes unifiées avec `LocalMLXModelStateBadge` ; confirmations de téléchargement et de suppression inchangées ; Découvrir aligné sur les mêmes lignes.
- [ ] Commit — `Models and Discover: unified rows and state badges`.

### Task 10: Documents — `Views/DocumentWorkspaceView.swift` (795)
- [ ] Cartes d'espace de travail et pièces jointes sur `localMLXSurface` ; extraction et cache vectoriel inchangés.
- [ ] Commit — `Documents: restyle workspace and attachment cards`.

### Task 11: Skills — `Views/SkillsCenterView.swift` (384) et ses extensions
- [ ] Déjà découpé : pas de découpage. Restyler `+List` et `+Detail` seulement. Import (ZIP, GitHub Markdown) et activation inchangés.
- [ ] Commit — `Skills: restyle list and detail`.

### Task 12: Comparer et Télémétrie — `Views/ModelComparisonView.swift` (369), `Views/TelemetryChartView.swift` (914), `Views/GenerationMetricsView.swift` (142)
- [ ] Palette commune ; `AXChartDescriptor` pour chaque graphique (point ouvert de l'audit).
- [ ] Commit — `Compare and telemetry: shared palette and chart accessibility`.

### Task 13: Historique et inspecteur — `Views/ConversationHistoryView.swift` (815), `Views/ChatInspectorView.swift` (810)
- [ ] Lignes et en-têtes alignés sur les composants existants ; l'inspecteur garde son état replié par défaut.
- [ ] Commit — `History and inspector: shared rows and headers`.

### Task 14: Barre de menus et feuilles secondaires — `Views/MenuBarPopoverView.swift` (230), `ContentView.swift` (feuilles renommer et assigner projet)
- [ ] Une seule recherche de fenêtre partagée (aujourd'hui dupliquée entre `MyApp.swift` et `MenuBarPopoverView.swift`).
- [ ] Commit — `Menu bar: shared window lookup`.

### Task 15: Accessibilité et localisation
- [ ] Dynamic Type sur chaque écran ; libellés VoiceOver sur les nouveaux éléments ; chaque chaîne ajoutée depuis le début a `fr` `translated`.
- [ ] Commit — `Accessibility and localization pass`.

## Validation finale

### Task 16: Vérification globale
- [ ] `xcodebuild build` macOS et iOS Simulator ; `xcodebuild test` complet macOS (142 tests existants + nouveaux).
- [ ] Contrôles manuels sur le Mac (clair/sombre, français en grande taille, VoiceOver, raccourcis, 920 pt) : à noter comme non vérifiés si non faits.
- [ ] Compteurs de tests dans `README.md` et `Agent.md` mis à jour si changés.

## Hors périmètre (à décider à part)

- Renommer `Agent.md` en `CLAUDE.md` et réorganiser les consignes (`AGENTS.md`, `stat.md`, `docs/`).
