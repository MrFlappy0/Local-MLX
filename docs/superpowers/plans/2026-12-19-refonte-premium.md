# Refonte premium de Local MLX — plan d'implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Refondre toute l'interface de Local MLX (macOS, iPadOS, iPhone) dans un registre premium et natif, avec un usage quotidien centré sur la conversation et les réglages avancés repliés, sans changer la logique métier.

**Architecture:** Fondations partagées d'abord (tokens dans `LocalMLXTheme.swift`, composants communs), puis la coque de navigation, puis le chat, puis les lots A à I du plan existant `docs/REDESIGN_PLAN.md`. Chaque tâche compile seule et se termine par un commit.

**Tech Stack:** SwiftUI (Swift 6, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`), Swift Testing, Xcode 27.3, Swift Charts pour la télémétrie.

**Spec:** [docs/superpowers/specs/2026-12-19-refonte-premium-design.md](../specs/2026-12-19-refonte-premium-design.md)

## Global Constraints

- macOS 27.0 et iOS / iPadOS 27.0 minimum ; pas de visionOS.
- Chaînes UI en anglais dans le code ; chaque chaîne nouvelle ou modifiée a une traduction `fr` `translated` dans `Localizable.xcstrings`.
- Aucune modification de la logique de génération MLX, de la persistance, d'iCloud, de l'API locale, de MCP ou des confirmations existantes.
- Liquid Glass uniquement sur la couche de navigation et de contrôle (`localMLXGlass`, `localMLXGlassButton`, `localMLXFloatingGlass`) ; le contenu reste sur `localMLXSurface`.
- Réduire les animations : toute animation passe par `LocalMLXTheme.Motion.resolved`.
- Dynamic Type, VoiceOver, navigation clavier macOS (⌘N, ⌘K, ⌘1–7, ⌘I, ⌘L, ⇧⌘C, ⇧⌘T, ⇧⌘B, ⇧⌘M, ⇧⌘U, ⌘.) conservés.
- Pas de nouvelle dépendance.
- Le fichier `Local MLX.xcodeproj/xcuserdata/.../xcschememanagement.plist` modifié avant ce plan n'est jamais ajouté aux commits.
- Commit après chaque tâche terminée, un seul sujet par commit, sans ligne d'attribution.

## Review Focus

1. Texte français long (+30 %) dans un bouton ou un libellé de pastille : aucune troncature qui cache l'action. Test : build + contrôle visuel en `fr` à la taille de texte la plus grande.
2. Aucun modèle installé ni chargé : l'état vide propose une action claire (ouvrir Modèles). Test : `ModelStateTests` (Tâche 2).
3. Téléchargement interrompu : la pastille passe en erreur sans perdre la progression affichée. Test : contrôle visuel + tests `HubCache` existants.
4. Réduire les animations activé : aucune transition du composeur ni de l'inspecteur. Test : contrôle visuel.
5. Fenêtre à la largeur minimale (920 pt) : la barre latérale et la barre d'outils ne se chevauchent pas. Test : contrôle visuel sur macOS.

---

## Phase 1 — Fondations

### Task 1: Tokens de thème consolidés

**Files:**
- Modify: `Local MLX/LocalMLXTheme.swift`

**Interfaces:**
- Consumes: rien.
- Produces: `LocalMLXTheme.Radius` (inchangé), `LocalMLXTheme.Surface` (nouveau namespace : `canvas`, `card`, `subtle`, `hairline`), `LocalMLXTheme.Elevation` (nouveau : `none` et `floating` à partir de `cardShadow`). Les alias existants (`canvasBackground`, `cardBackground`, `subtleFill`, `hairline`, `cardShadow`) restent et renvoient vers les nouveaux tokens, pour ne casser aucun écran.

- [ ] **Step 1: Écrire le test de cohérence des tokens**

Créer `Local MLXTests/LocalMLXThemeTests.swift` avec un suite `@Suite("Theme tokens")` contenant un `@Test` qui vérifie que `LocalMLXTheme.Radius.small < Radius.medium < Radius.large < Radius.bubble < Radius.composer`.

- [ ] **Step 2: Lancer le test, vérifier qu'il échoue**

Run: `xcodebuild test -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "platform=macOS" CODE_SIGNING_ALLOWED=NO -only-testing:"Local MLXTests/Theme tokens"`
Expected: échec de compilation tant que le suite n'est pas branché au target de test (sinon PASS, auquel cas passer à l'étape 3).

- [ ] **Step 3: Ajouter les namespaces `Surface` et `Elevation`**

Dans `LocalMLXTheme.swift`, ajouter `enum Surface` (propriétés `static let` qui pointent vers `canvasBackground`, `cardBackground`, `subtleFill`, `hairline`) et `enum Elevation` (`none: Color = .clear`, `floating: Color = cardShadow`). Ne rien supprimer.

- [ ] **Step 4: Relancer le test et le build macOS**

Run: `xcodebuild build -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "platform=macOS" CODE_SIGNING_ALLOWED=NO`
Expected: BUILD SUCCEEDED, test PASS.

- [ ] **Step 5: Commit**

```bash
git add "Local MLX/LocalMLXTheme.swift" "Local MLXTests/LocalMLXThemeTests.swift"
git commit -m "Theme: consolidate surface and elevation tokens"
```

### Task 2: Composants communs et état du modèle

**Files:**
- Modify: `Local MLX/LocalMLXTheme.swift` (ajout des composants, à côté de `LocalMLXStatusPill` et `LocalMLXMetricBadge`)
- Create: `Local MLX/Models/LocalModelState.swift`
- Create: `Local MLXTests/LocalModelStateTests.swift`

**Interfaces:**
- Consumes: `LocalMLXTheme.Surface`, `LocalMLXTheme.Typography` (Tâche 1).
- Produces:
  - `enum LocalModelState: Equatable, Sendable { case none, loading(name: String), ready(name: String), failed(name: String) }` avec `var title: LocalizedStringResource`.
  - `struct LocalMLXModelStateBadge: View` (init `state: LocalModelState`).
  - `struct LocalMLXCard<Content: View>: View` (init `@ViewBuilder content`, utilise `localMLXSurface`).
  - `struct LocalMLXListRow<Leading: View, Trailing: View>: View`.
  - `struct LocalMLXSectionHeader: View` (init `title: LocalizedStringResource`).

- [ ] **Step 1: Test de l'état du modèle**

`LocalModelStateTests` : `@Test` vérifiant que `LocalModelState.none.title` est différent de `.ready(name: "x").title` et que `.loading` et `.failed` ont des titres distincts.

- [ ] **Step 2: Lancer le test, vérifier qu'il échoue**

Run: `xcodebuild test -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "platform=macOS" CODE_SIGNING_ALLOWED=NO -only-testing:"Local MLXTests/LocalModelStateTests"`
Expected: FAIL (type non défini).

- [ ] **Step 3: Implémenter `LocalModelState` dans `Local MLX/Models/LocalModelState.swift`**

Enum et propriété `title` comme dans Produces. Les chaînes passent par `LocalizedStringResource` avec des clés en anglais.

- [ ] **Step 4: Implémenter les composants dans `LocalMLXTheme.swift`**

`LocalMLXModelStateBadge` reprend `LocalMLXStatusPill` (couleurs `successTint`, `warningTint`, `dangerTint`, `accentWash`). `LocalMLXCard`, `LocalMLXListRow`, `LocalMLXSectionHeader` utilisent `Typography.sectionLabel` et `Spacing`. Aucun écran n'est encore migré.

- [ ] **Step 5: Test vert + build macOS et iOS Simulator**

Run: `xcodebuild test -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "platform=macOS" CODE_SIGNING_ALLOWED=NO -only-testing:"Local MLXTests/LocalModelStateTests"`
Run: `xcodebuild build -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "generic/platform=iOS Simulator" CODE_SIGNING_ALLOWED=NO`
Expected: PASS et BUILD SUCCEEDED.

- [ ] **Step 6: Traductions**

Ajouter les clés `LocalModelState` (en anglais, `fr` `translated`) dans `Local MLX/Localizable.xcstrings`.

- [ ] **Step 7: Commit**

```bash
git add "Local MLX/LocalMLXTheme.swift" "Local MLX/Models/LocalModelState.swift" "Local MLXTests/LocalModelStateTests.swift" "Local MLX/Localizable.xcstrings"
git commit -m "Components: shared card, row, header and model state badge"
```

---

## Phase 2 — Coque de navigation

### Task 3: Coque macOS et iPadOS

**Files:**
- Modify: `Local MLX/ContentView.swift` (ou `MacOSRootView` selon l'emplacement actuel)
- Modify: `Local MLX/Views/ChatInspectorView.swift` (inspecteur replié par défaut)

**Interfaces:**
- Consumes: `LocalModelState`, `LocalMLXModelStateBadge` (Tâche 2).
- Produces: barre latérale à sections (Nouvelle conversation, conversations récentes, Modèles, Découvrir, Documents, Skills, MCP, Comparer) ; sélecteur de modèle dans la barre d'outils, affichant `LocalMLXModelStateBadge`.

- [ ] **Step 1: Lire la coque actuelle et noter les raccourcis**

Ouvrir `ContentView.swift`, repérer les `.keyboardShortcut` et les `NavigationSplitView`. Aucun raccourci ne doit disparaître.

- [ ] **Step 2: Déplacer le sélecteur de modèle dans la barre d'outils**

Remplacer l'affichage actuel du modèle par un sélecteur `Menu` contenant `LocalMLXModelStateBadge`.

- [ ] **Step 3: Replier l'inspecteur par défaut**

Dans `ChatInspectorView`, l'état initial est fermé. ⌘I l'ouvre.

- [ ] **Step 4: Build et contrôle visuel**

Run: `xcodebuild build -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "platform=macOS" CODE_SIGNING_ALLOWED=NO`
Contrôle : fenêtre à 920 pt, mode clair et sombre, raccourcis ⌘1–7 et ⌘I toujours actifs.

- [ ] **Step 5: Commit**

```bash
git add "Local MLX/ContentView.swift" "Local MLX/Views/ChatInspectorView.swift"
git commit -m "Shell: macOS sidebar, model picker in toolbar, collapsed inspector"
```

### Task 4: Coque iPhone

**Files:**
- Modify: `Local MLX/IOSRootView.swift` (ou équivalent)
- Modify: `Local MLX/Views/AppSettingsView.swift` (point d'entrée pour les réglages avancés)

**Interfaces:**
- Consumes: `LocalMLXModelStateBadge` (Tâche 2).
- Produces: `TabView` à quatre onglets (Chat, Modèles, Historique, Réglages). Les paramètres de génération s'ouvrent en feuille depuis la conversation.

- [ ] **Step 1: Relever les onglets et les feuilles actuelles**

Lister les destinations existantes (`Documents`, `Skills`, `Compare` aujourd'hui en feuilles modales) et vérifier qu'elles restent accessibles depuis un des quatre onglets.

- [ ] **Step 2: Réduire la barre d'onglets à quatre entrées**

Déplacer Documents, Skills et Compare dans Modèles ou Réglages selon leur usage.

- [ ] **Step 3: Build iOS Simulator**

Run: `xcodebuild build -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "generic/platform=iOS Simulator" CODE_SIGNING_ALLOWED=NO`
Expected: BUILD SUCCEEDED.

- [ ] **Step 4: Commit**

```bash
git add "Local MLX/IOSRootView.swift" "Local MLX/Views/AppSettingsView.swift"
git commit -m "Shell: iPhone four-tab navigation"
```

---

## Phase 3 — Chat et logique

### Task 5: Chat au centre, composeur flottant

**Files:**
- Modify: `Local MLX/Views/ChatView.swift` (1 351 lignes : ne migrer que la mise en page, pas la logique)
- Modify: `Local MLX/Views/ChatHeaderView.swift`
- Modify: `Local MLX/Views/ChatComposerView.swift`
- Modify: `Local MLX/Views/ChatTranscriptView.swift`

**Interfaces:**
- Consumes: `LocalMLXTheme.Radius.composer`, `ChatStyle.columnWidth`, `localMLXFloatingGlass` (existants).
- Produces: aucune nouvelle API publique.

- [ ] **Step 1: Migrer la colonne de texte sur `ChatStyle.columnWidth`**

Vérifier que la transcription et le composeur partagent la même largeur maximale.

- [ ] **Step 2: Composeur flottant**

Le composeur reste en `localMLXFloatingGlass` ; le contenu derrière reste lisible (contraste vérifié en mode sombre).

- [ ] **Step 3: Build macOS, puis contrôle visuel**

Run: `xcodebuild build -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "platform=macOS" CODE_SIGNING_ALLOWED=NO`
Contrôle : conversation longue, bulles utilisateur et réponses, mode Réduire les animations.

- [ ] **Step 4: Commit**

```bash
git add "Local MLX/Views/ChatView.swift" "Local MLX/Views/ChatHeaderView.swift" "Local MLX/Views/ChatComposerView.swift" "Local MLX/Views/ChatTranscriptView.swift"
git commit -m "Chat: centred column and floating composer"
```

### Task 6: Logique — modèle persistant et palette de commandes

**Files:**
- Modify: `Local MLX/Views/ChatToolbarRules.swift` (ou fichier équivalent contenant `ChatToolbarRules`)
- Modify: `Local MLX/Views/ChatView.swift` (appel de la règle à la création d'une conversation)
- Create: `Local MLXTests/ChatModelPersistenceTests.swift`

**Interfaces:**
- Consumes: `LocalModelState` (Tâche 2).
- Produces: `ChatToolbarRules.modelForNewConversation(lastUsed: LocalModelID?, installed: [LocalModelID]) -> LocalModelID?` : renvoie `lastUsed` s'il est installé, sinon `nil`.

- [ ] **Step 1: Test**

`ChatModelPersistenceTests` : `@Test` — si `lastUsed` est installé, il est renvoyé ; s'il ne l'est pas, `nil` ; si la liste est vide, `nil`.

- [ ] **Step 2: Lancer le test, vérifier qu'il échoue**

Run: `xcodebuild test -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "platform=macOS" CODE_SIGNING_ALLOWED=NO -only-testing:"Local MLXTests/ChatModelPersistenceTests"`
Expected: FAIL.

- [ ] **Step 3: Implémenter la règle**

Ajouter la fonction statique dans `ChatToolbarRules`. Pas de nouvel état persistant : `lastUsed` vient du réglage existant.

- [ ] **Step 4: Tests verts**

Même commande, Expected: PASS.

- [ ] **Step 5: Palette ⌘K**

Regrouper les 16 commandes slash dans la palette existante, par catégorie (Conversation, Modèle, Génération, Avancé). Aucune commande retirée ; les commandes slash restent fonctionnelles.

- [ ] **Step 6: Traductions et commit**

Ajouter les nouvelles chaînes (`fr` `translated`).

```bash
git add "Local MLX/Views/ChatToolbarRules.swift" "Local MLX/Views/ChatView.swift" "Local MLXTests/ChatModelPersistenceTests.swift" "Local MLX/Localizable.xcstrings"
git commit -m "Chat: new conversation keeps last model; grouped command palette"
```

---

## Phase 4 — Lots A à I (plan existant `docs/REDESIGN_PLAN.md`)

Chaque lot : appliquer les composants et tokens des Tâches 1–2, garder la logique métier, build macOS et iOS, commit.

### Task 7: Lot A — Réglages

**Files:** Modify `Local MLX/Views/AppSettingsView.swift` (599 lignes).
**Interfaces:** Consumes `LocalMLXSectionHeader`, `LocalMLXCard`. Produces: aucune.
- [ ] Sections en cartes ; en-têtes via `Typography`.
- [ ] Groupes Développeur (API locale, MCP) et Performance (benchmarks) placés en dernier.
- [ ] Build macOS + iOS ; contrôle largeur minimale de la fenêtre de réglages.
- [ ] Commit : `Settings: card sections and developer group`.

### Task 8: Lot B — Modèles

**Files:** Modify `Local MLX/Views/ModelLibraryView.swift`, `Local MLX/Views/ModelCenterView.swift` (744 lignes), `Local MLX/Models/ModelCatalogRow.swift`.
**Interfaces:** Consumes `LocalMLXListRow`, `LocalMLXModelStateBadge`. Produces: aucune.
- [ ] Lignes unifiées avec pastille d'état.
- [ ] Confirmations de téléchargement et de suppression inchangées (vérifier le texte et le comportement).
- [ ] Feuille de détail s'ouvre au clavier.
- [ ] Build + commit : `Models: unified rows and state badges`.

### Task 9: Lot C — Découvrir

**Files:** Modify `Local MLX/Views/ModelCenterView.swift` (section Découvrir uniquement).
**Interfaces:** Consumes `LocalMLXListRow`. Produces: aucune.
- [ ] Présentation alignée sur le lot B ; aucune modification de la source ni du réseau.
- [ ] Build + commit : `Discover: align catalog presentation with models`.

### Task 10: Lot D — Documents

**Files:** Modify `Local MLX/Views/DocumentWorkspaceView.swift` (596 lignes).
**Interfaces:** Consumes `LocalMLXCard`. Produces: aucune.
- [ ] Cartes d'espace de travail et de pièces jointes restylées.
- [ ] Extraction et cache vectoriel inchangés.
- [ ] Build + commit : `Documents: restyle workspace and attachment cards`.

### Task 11: Lot E — Skills

**Files:** Modify `Local MLX/Views/SkillsCenterView.swift` (941 lignes) ; créer les fichiers découpés dans `Local MLX/Views/Skills/`.
**Interfaces:** Consumes `LocalMLXCard`, `LocalMLXListRow`. Produces: sous-vues `SkillsCategoryList`, `SkillRowView`, `SkillImportView` (chacune < 400 lignes).
- [ ] Découper avant de restyler : une tâche de commit par sous-vue extraite, sans changement visuel.
- [ ] Restyler les sous-vues.
- [ ] Vérifier que l'import (ZIP, GitHub Markdown) et l'activation des skills fonctionnent comme avant.
- [ ] Build + commit par étape.

### Task 12: Lot F — Comparer et Télémétrie

**Files:** Modify `Local MLX/Views/ModelComparisonView.swift`, `Local MLX/Views/TelemetryChartView.swift` (735 lignes), `Local MLX/Views/GenerationMetricsView.swift`.
**Interfaces:** Consumes `LocalMLXCard`, `LocalMLXMetricBadge`. Produces: `AXChartDescriptor` pour chaque graphique.
- [ ] Graphiques : même palette, `AXChartDescriptor` ajouté (point ouvert de l'audit).
- [ ] Build + commit : `Compare and telemetry: shared cards and chart accessibility`.

### Task 13: Lot G — Historique et inspecteur

**Files:** Modify `Local MLX/Views/ConversationHistoryView.swift`, `Local MLX/Views/ChatInspectorView.swift` (671 lignes).
**Interfaces:** Consumes `LocalMLXListRow`, `LocalMLXSectionHeader`. Produces: aucune.
- [ ] Lignes et en-têtes alignés sur les tokens.
- [ ] Build + commit : `History and inspector: shared rows and headers`.

### Task 14: Lot H — Barre de menus et fenêtres secondaires

**Files:** Modify `Local MLX/MenuBarPopoverView.swift`, `Local MLX/ContentView.swift` (feuilles renommer, assigner projet), `Local MLX/MyApp.swift`.
**Interfaces:** Produces: `enum WindowLookup` (helper unique remplaçant la recherche de fenêtre dupliquée entre `MyApp.swift` et `MenuBarPopoverView.swift`).
- [ ] Extraire le helper de fenêtre, l'utiliser aux deux endroits.
- [ ] Restyler les feuilles renommer et assigner projet.
- [ ] Build macOS + commit : `Menu bar: shared window lookup and restyled sheets`.

### Task 15: Lot I — Accessibilité et localisation

**Files:** Parcours sur tous les écrans ; `Local MLX/Localizable.xcstrings`.
**Interfaces:** Aucune.
- [ ] Dynamic Type sur chaque écran (taille maximale, français).
- [ ] VoiceOver : libellés et indices sur les nouveaux éléments.
- [ ] Toutes les chaînes ajoutées depuis le début ont `fr` `translated` (vérifier avec `LocalizationStatus` Xcode).
- [ ] Commit : `Accessibility and localization pass`.

---

## Validation finale

### Task 16: Vérification globale

**Files:** Modify `README.md`, `Agent.md` (compteurs de tests et de clés mis à jour s'ils changent).

- [ ] **Step 1: Build macOS**

Run: `xcodebuild build -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "platform=macOS" CODE_SIGNING_ALLOWED=NO`
Expected: BUILD SUCCEEDED.

- [ ] **Step 2: Build iOS Simulator**

Run: `xcodebuild build -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "generic/platform=iOS Simulator" CODE_SIGNING_ALLOWED=NO`
Expected: BUILD SUCCEEDED.

- [ ] **Step 3: Tests**

Run: `xcodebuild test -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "platform=macOS" CODE_SIGNING_ALLOWED=NO`
Expected: tous les tests passent (142 existants + les nouveaux).

- [ ] **Step 4: Contrôles manuels (sur le Mac de travail)**

Mode clair et sombre ; français à la plus grande taille de texte ; VoiceOver sur l'action principale ; raccourcis clavier ; fenêtre à 920 pt. Noter ce qui n'a pas été vérifié.

- [ ] **Step 5: Commit des compteurs**

```bash
git add README.md Agent.md
git commit -m "Docs: refresh test and key counts after redesign"
```

---

## Hors périmètre (à confirmer séparément)

- Renommer `Agent.md` en `CLAUDE.md` et réorganiser les consignes (`AGENTS.md`, `stat.md`, `docs/`). Ce n'est pas dans le design validé : à décider à part.
- Les écrans sans lot dans `REDESIGN_PLAN.md` (Chat inspector détaillé, menu bar popover) sont couverts par les Tâches 3, 4 et 14.
