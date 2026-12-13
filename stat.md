# Audit complet, architecture et optimisations — Local MLX

Ce document synthétise l’audit technique réalisé sur **Local MLX**, l’ensemble des améliorations apportées au moteur d’inférence MLX, à l’interface SwiftUI (Liquid Glass macOS 26+ / iOS 26+), aux intégrations natives Apple, à la synchronisation iCloud opt-in, à l’identité visuelle (`AppIcon`) et au kit open-source.

---

## 1. Audit approfondi de l’existant et bugs corrigés

Avant cette mise à niveau, le dépôt disposait déjà d’une base solide en Swift 6 :
- Acteur `LocalChatEngine` isolant `ModelContainer` et `ChatSession` (`mlx-swift-lm` 3.33.0).
- Extraction locale de documents (PDF, images OCR/vision, texte, Markdown, CSV), espaces documentaires BM25, serveur API loopback `127.0.0.1` opt-in, dictée locale et synthèse vocale système.
- Stockage atomique des conversations avec quarantaine et sauvegarde JSON versionnée.

### Limites et bugs critiques identifiés lors de l’audit
1. **Goulots I/O et invalidations SwiftUI pendant le streaming** :
   - `LocalChatViewModel.saveCurrentConversationIfNeeded()` appelait `conversationStore.load()`, puis `conversationStore.save()`, puis `refreshRecentConversations()`, provoquant jusqu’à **3 relectures et décodages JSON complets de tout l’historique** toutes les 2 secondes pendant la génération.
   - `recordLiveThroughputSample()` mutait `liveGeneratedCharacters` et `liveTokensPerSecond` à chaque token reçu (50–150+ Hz) au lieu de les regrouper dans le flush 35 ms.
2. **Goulot O(N²) et double lecture dans `LocalDocumentWorkspaceStore`** :
   - `chunks(in:)` allouait `String(characters[..<start])` à chaque bloc de 1 000 caractères pour compter les sauts de ligne, et `retrievedAttachments` décodait deux fois l’archive JSON de l’espace documentaire.
   - Absence de cache d’indexation BM25 en mémoire.
3. **Duplication du tour utilisateur lors de l’édition/régénération** :
   - `editLatestPrompt` et `regenerateLatestResponse` passaient le dernier message utilisateur dans `engine.restore(history:)` tout en le renvoyant ensuite via `engine.streamResponse(to:)`.
4. **Deux bugs bloquants dans `LocalAPIServer`** (détectés par les nouveaux tests d’intégration loopback) :
   - `NWListener(using: parameters, on: endpointPort)` échouait avec `NWError error 22 - Invalid argument` car `parameters.requiredLocalEndpoint` spécifiait déjà le port.
   - `sendStreaming` envoyait les en-têtes et les chunks SSE avec `isComplete: false` dans `NWConnection.send`, bloquant la complétion de la trame avant le marqueur final `0\r\n\r\n`.
   - `LocalAPIChatRequest.stream` était obligatoire alors que les clients OpenAI standard l’omettent par défaut (`false`).
5. **Boucle KVO `MenuBarExtra` sous macOS 27.2** :
   - La liaison directe `isInserted: $showMenuBarExtra` sur `@AppStorage` déclenchait une boucle `MenuBarExtraController.observeValue` → `ScalarUserDefaultsValueTransform.writeValue` → `AppGraph.graphDidChange()`.

---

## 2. Moteur MLX & optimisations de performance

### 2.1 Profils MLX et paramètres bas niveau (`GenerationSettings.swift` & `GenerationSettingsStore.swift`)
Ajout du type `MLXPerformanceProfile` avec trois profils adaptés à Apple Silicon :
- **`maxPerformance` (Vitesse max)** : `cacheLimit = 75 %` de `GPU.maxRecommendedWorkingSetBytes()`, `prefillStepSize = 1024`, KV-cache non quantifié et sans plafond par défaut.
- **`balanced` (Équilibré — défaut macOS)** : `cacheLimit = 50 %`, `prefillStepSize = 512`, `maxKVSize = 8192`.
- **`lowMemory` (Mémoire réduite — défaut iOS)** : `cacheLimit = 30 %`, `prefillStepSize = 256`, quantification KV `8 bits`, `maxKVSize = 4096`.

Les utilisateurs peuvent également surcharger explicitement dans **Réglages → Génération → Performance MLX** :
- **Quantification du cache KV** : Défaut du profil / `8 bits` / `4 bits`.
- **Fenêtre KV maximale** (`512` à `131 072` jetons).
- **Taille de bloc de pré-remplissage** (`64` à `4 096` jetons).

Tous les anciens fichiers JSON de réglages restent compatibles grâce aux valeurs par défaut dans `init(from:)`.

### 2.2 Gestion mémoire GPU, Speculative Decoding & Benchmark (`LocalChatEngine.swift`)
- **Purge et politique mémoire GPU** : `Memory.clearCache()` est appelé avant chargement et lors du déchargement ; `applyMemoryPolicy(for:)` borne `Memory.cacheLimit` proportionnellement à `GPU.maxRecommendedWorkingSetBytes()`.
- **Mesures matérielles exactes** : temps de chargement (`lastModelLoadDuration`), taille réelle des tenseurs (`container.memory().total`) et cliché mémoire GPU `MLXMemorySnapshot` (`activeBytes`, `cacheBytes`, `peakBytes`, `recommendedMaxBytes`, `modelBytes`).
- **Support du décodage spéculatif (`SpeculativeDecodingConfig`)** : chargement différé d’un modèle brouillon (`draftModelBytes`, `memoryPolicy: .recommendedWorkingSet`) pour les modèles texte, avec remontée de `speculativeAcceptanceRate` dans `GenerationMetrics`.
- **Benchmark intégré déterministe (`runBenchmark`)** : s’exécute dans un `ChatSession` jetable (`temperature = 0`, `seed = 42`, prompt fixe) sans altérer la conversation active, et mesure TTFT, `prefill tok/s`, `generation tok/s`, empreinte modèle et pic mémoire GPU.
- **Mode Réflexion (`enableThinking`) & préservation du cache KV (`LocalChatEngine.swift`, `GenerationSettings.swift`)** : réglage `enableThinking` transmis via `session.additionalContext["enable_thinking"]` (dans `streamResponse`, `runBenchmark` et `streamExternalCompletion`, avec bascule **Réflexion activée / Mode rapide** dans l’en-tête et l’inspecteur) ; garde `guard session.instructions != normalized else { return }` dans `setInstructions(_:)` pour éviter d’invalider le préfixe de cache KV entre deux tours quand le prompt système n’a pas changé.
- **Warm-up silencieux & Keep-Alive configurable (`LocalChatEngine.swift`, `LocalChatViewModel.swift`, `ChatInspectorView.swift`)** : passe de pré-échauffement 1 jeton `warmUpLoadedModel()` exécutée silencieusement après chaque chargement de modèle ; durée de rétention en mémoire réglable (`5 min`, `15 min`, `30 min`, `1 h`, `Jamais`) depuis l’inspecteur ou `/keepalive`.
- **Appels d’outils structurés (`LocalToolCall.swift`, `LocalChatViewModel.swift`, `ChatInspectorView.swift`)** : activation opt-in par espace documentaire ; lorsque le modèle émet `<tool_call>{"name":"search_workspace","arguments":{"query":"..."}}</tool_call>`, `LocalChatViewModel` recherche localement via `LocalDocumentWorkspaceStore`, injecte les extraits bornés en citations et relance la réponse finale (limité à 1 aller-retour).
- **Branches de conversation réelles (`ChatMessage.swift`, `LocalChatViewModel.swift`, `ChatTranscriptView.swift`)** : chaque régénération conserve les réponses précédentes dans `ChatMessage.versions` (décodage rétrocompatible) avec sélecteur `< 1/2 >` (`selectMessageVersion`) resynchronisant la session MLX active.
- **Comparaison A/B côte à côte (`ModelComparisonView.swift`, `AppCoordinator.swift`)** : section dédiée `Comparer` (`Cmd+6`) exécutant séquentiellement deux modèles/quantifications sur un même prompt (pour préserver la mémoire unifiée) avec affichage côte à côte du Markdown, TTFT, débit `tok/s`, pic mémoire et badge « Plus rapide ».
- **Commandes slash interactives (`SlashCommand.swift`, `ChatComposerView.swift`, `ChatView.swift`)** :
  - 15 commandes dédiées (`/offthink`, `/onthink`, `/new`, `/clear`, `/model`, `/discover`, `/bench`, `/unload`, `/system`, `/temp`, `/profile`, `/keepalive`, `/export`, `/inspector`, `/help`), alias (`/nothink`, `/no_think`, `/fast`, `/think on`, `/think off`, `/?`) et échappement `//` pour envoyer un `/` littéral.
  - Exécution en préfixe sur un tour (`/offthink <prompt>` / `/onthink <prompt>`) sans écraser le réglage persistant de l’utilisateur, autocomplétion flottante navigable au clavier (flèches, `Tab`, `Entrée`, `Échap`), suggestions dynamiques pour `/model <nom>`, `/profile <nom>` et `/keepalive <durée>`, bannière de confirmation temporaire non bloquante (`ChatFeedbackBannerView`) et feuille `/help`.
- **Corrections d’état dans `ChatView.swift` & `LocalChatViewModel.swift`** : nettoyage effectif de `errorMessage` et `library.errorMessage` à la fermeture de l’alerte d’erreur, indicateur unifié `isBusy` (incluant `isBenchmarking`), déclencheur de focus externe sur le champ de saisie et export Markdown en mémoire via `currentConversationSnapshot()`.

### 2.3 Stockage, streaming coalescé et cache Hugging Face
- **`LocalConversationStore.swift`** : ajout de `readConversation(id:)` et mise à jour incrémentale de l’index dans `save(_:)` sans décoder les autres conversations du disque.
- **`LocalChatViewModel.swift`** :
  - Coalescence complète (texte, `.reasoning`, `liveGeneratedCharacters`, `liveTokensPerSecond` et `liveActivityManager.update`) dans le flush 35 ms.
  - Mise à jour en mémoire de `recentConversations` lors de la sauvegarde (zéro relecture complète pendant la génération).
  - Édition et régénération sur **n’importe quel tour** (`editPrompt(messageID:...)`, `regenerateResponse(forAssistantMessageID:...)`) en réhydratant `ChatSession` strictement avec les tours antérieurs à l’index cible.
- **`LocalDocumentWorkspaceStore.swift`** : comptage incrémental des sauts de ligne en O(1) amorti, suppression de la double lecture JSON dans `retrievedAttachments`, et cache BM25 en mémoire indexé par `(workspaceID, updatedAt)`.
- **`ModelCenterService.swift` & `AppSettingsView.swift`** : inspection de la taille réelle du cache `HubCache.default.cacheDirectory` (en ignorant les liens symboliques pour éviter le double comptage) et nettoyage opt-in avec confirmation sans toucher aux modèles installés sous `Application Support/Local MLX/Models`.

---

## 3. Refonte UI/UX moderne & Liquid Glass

- **Système visuel Liquid Glass & hiérarchie de surfaces (`LocalMLXTheme.swift`)** : surfaces sémantiques adaptatives (`canvasBackground`, `cardBackground`, `subtleFill`, `outline`), rayons unifiés (`10 / 14 / 18 pt`), modificateur `.localMLXSurface` avec ombre douce, et helper `localizedString(_:locale:)` respectant `@Environment(\.locale)`. L’effet `.localMLXGlass` (`GlassEffectContainer` `#available(iOS 26, macOS 26, *)`) est strictement réservé aux éléments flottants (compositeur, pop-up des commandes `/`, bouton de retour en bas) sans verre sur verre ni cartes plates blanches.
- **Refonte des états vides et hiérarchie d’actions (`ModelLibraryView.swift`, `ChatView.swift`, `DocumentWorkspaceView.swift`, `ConversationHistoryView.swift`)** :
  - État vide « Aucun modèle installé » repensé en carte centrée sur `canvasBackground` avec badge icône teinté, bouton principal unique (`Parcourir le catalogue`) et actions secondaires adaptatives via `ViewThatFits` (supprimant la troncature `Parcourir Hugging F...` et le texte en anglais).
  - Masquage de `ChatHeaderView` tant qu’aucun modèle n’est installé, refonte de `ChatEmptyState` et grille à 2 colonnes équilibrée dans `ChatReadyState` avec astuce sur les commandes slash.
  - Suppression du `NavigationSplitView` imbriqué dans `DocumentWorkspaceView.swift` (remplacé par une mise en page adaptative maître/détail macOS/iOS), bouton `Restore Backup` sur l’historique vide, et garde `#if os(macOS)` sur les largeurs minimales de feuilles modales.
- **Panneau Découvrir Hugging Face avancé (`AppleSiliconHardware.swift`, `ModelCenterService.swift`, `ModelCenterView.swift`)** : hub dédié inspiré de LM Studio / Ollama (section principale `Découvrir` ou feuille modale) avec bascule Texte/Vision compacte (`.labelsHidden()`), puces de familles, **filtre par organisation** (`mlx-community`, `lmstudio-community`, `Qwen`, `prism-ml`), **budget taille max** (presets `≤ 4..32 Go` + curseur `2–64 Go`), filtre de quantification, filtre `Compatible RAM (<mémoire>)`, **pagination infinie « Charger plus de modèles »** (tranches de 60 jusqu’à 240), **détection de reprise** dans `HubCache` (`Reprendre (X Go)`), pastilles de **licence** (`cardData`) et **estimation de débit théorique** Apple Silicon (bande passante M1/M2/M3/M4 Base/Pro/Max/Ultra via `sysctlbyname`). L’hydratation en arrière-plan (`?blobs=true&cardData=true` avec cache mémoire et concurrence bornée à 6) renseigne tailles exactes, poids `.safetensors`, paramètres et compatibilité RAM réelle.
- **Inspecteur droit, barre latérale & réglages (`ChatInspectorView.swift`, `ContentView.swift`, `CommandPaletteView.swift`, `MenuBarPopoverView.swift`, `FirstLaunchPresentationView.swift`, `GenerationSettingsView.swift`, `LocalAPIServerSettingsView.swift`, `AppSettingsView.swift`, `ModelSetupWizardView.swift`)** :
  - Inspecteur droit (`Cmd+I`) avec menus déroulants natifs (évitant la troncature des segments en français), barre latérale macOS à translucidité native (`List(selection:)`), bouton flottant de bas de discussion conditionnel via `onScrollGeometryChange`, et masquage de la boîte mémoire vide dans `MenuBarPopoverView`.

---

## 4. Intégrations natives macOS, iOS, App Intents, Handoff & iCloud

- **macOS (`MyApp.swift`, `MenuBarPopoverView.swift`)** : `MenuBarExtra` (`.window`) avec mémoire GPU, débit, prompt rapide ; scène `Settings` native (`Cmd+,`) ; menus étendus **Fichier**, **Présentation** (`Cmd+1..6` pour Discussion / Découvrir / Modèles / Documents / Historique / Comparer, `Cmd+I` pour l’inspecteur) et **Modèle** (`Cmd+Shift+T` mode Réflexion, `Cmd+Shift+B` benchmark, `Cmd+Shift+M` gestionnaire de modèles, `Cmd+Shift+U` déchargement, `Cmd+.` arrêt de génération).
- **API locale (`LocalAPIServer.swift`, `LocalAPIServerSettingsView.swift`)** : jeton statique persistant optionnel stocké dans le Trousseau (`LocalAPIKeychainStore`) avec bouton de régénération, et **préréglages d’intégration 1 clic** pour **Continue**, **Cursor**, **Zed** et **Claude Code**.
- **Widgets & Dynamic Island (`LocalMLXWidgets/`, `LocalMLXShared/`, `Local MLX.xcodeproj/project.xcproj`)** : ajout de la cible `LocalMLXWidgets` (`app-extension`, iOS & macOS) partageant `LocalMLXShared` et le groupe d’apps `group.com.theonoel.LocalMLX` dans les entitlements (code prêt pour intégration en phase d’incorporation Xcode *Embed Foundation Extensions*).
- **Synchronisation iCloud opt-in (`iCloudConversationSyncService.swift`)** : désactivée par défaut, fusion non destructive par `updatedAt` via `NSFileCoordinator`.

---

## 5. Icône d’application & Kit Open-Source

- **`AppIcon.appiconset`** (`Local MLX/Assets.xcassets/AppIcon.appiconset/`) : icône carrée 1024×1024 sobre à la Apple en style **Liquid Glass** (« MLX » sculpté dans une tuile en verre dépoli sur fond graphite sombre) déclinée pour iOS et macOS.
- **Kit Open-Source & CI** :
  - [LICENSE](LICENSE) (MIT — Théo Noël / `@MrFlappy0`)
  - [README.md](README.md) (présentation, fonctionnalités, architecture, guide des modèles, build/tests)
  - [CONTRIBUTING.md](CONTRIBUTING.md) et [SECURITY.md](SECURITY.md)
  - [.github/workflows/ci.yml](.github/workflows/ci.yml) (tests macOS + build iOS Simulator avec `CODE_SIGNING_ALLOWED=NO`)
- **Localisation (`Local MLX/Localizable.xcstrings`)** : catalogue complet EN/FR porté à **898 clés**, suppression de tous les contournements `String(localized:)` dans les vues UI au profit de `LocalizedStringKey` ou `localizedString(_:locale:)`, ajout des traductions manquantes (accueil `FirstLaunchPresentationView`, réglages `GenerationSettingsView`, `LocalAPIServerSettingsView`, métriques, commandes slash, badges RAM/poids/paramètres/licences, comparaison A/B, télémétrie, artifacts, projets/épinglage, prompts personnalisés, MCP local et états vides) et prévention des collisions de symboles Swift.

---

## 6. Moteur Haute Performance Multi-Puces (M1–M5 & iPhone A17–A19) & Fonctionnalités Leader

### 6.1 Schéma Release, Wired Memory & KV-Cache adaptatif
- **Schéma `Local MLX (Performance).xcscheme`** : lancement en configuration **Release** (`-O3`, sans LLDB ni shader debug Metal) pour éliminer la perte 3×–10× liée au mode `Debug` (`-O0` / `-Onone` / `assert()` dans `Cmlx`). Un bandeau d’alerte `#if DEBUG` prévient l’utilisateur dans l’inspecteur et les réglages.
- **Profils matériels Apple Silicon & iPhone (`AppleSiliconHardware.swift`)** :
  - Détection complète **M1 à M5** (Base / Pro / Max / Ultra, dont **M5 Pro 307 Go/s**, **M5 Max 614 Go/s**) via `machdep.cpu.brand_string` sur macOS.
  - Détection **iPhone / iPad** via `hw.machine` (**A16 Bionic**, **A17 Pro**, **A18 / A18 Pro**, **A19 / A19 Pro**, iPad M1/M2/M4).
  - Budgets adaptatifs selon la plateforme et la RAM unifiée (`recommendedWiredFraction`, `recommendedCacheLimitFraction`, `recommendedPrefillStepSize`, `recommendedMaxKVSize`), avec plafonds conservateurs anti-Jetsam sur iOS (`≤ 62 %` wired sur ≥ 8 Go, `≤ 50 %` sur < 8 Go).
- **Épinglage mémoire Metal (`LocalChatEngine.swift`)** :
  - Encapsulation de `streamResponse`, `runBenchmark`, `warmUpLoadedModel` et `streamExternalCompletion` via `WiredMemoryTicket` (`WiredFixedPolicy`), sans `Memory.clearCache()` destructeur à la sortie du warm-up ou du benchmark.
  - `balanced.defaultMaxKVSize = nil` sur macOS (`KVCacheSimple` au lieu de `RotatingKVCache`), `initialSettings` transmis dès `load(...)`, cache de session préfixe KV pour les requêtes API `/v1/chat/completions`, et correction de `ModelCenterCatalogPolicy.kind(from:)` / `ModelLibraryRepository` pour ne plus router `gemma3_text` / `gemma4_text` vers `VLMModelFactory`.

### 6.2 Refonte Markdown O(L), Chat Fluide & Télémétrie Swift Charts
- **`MarkdownMessageView.swift`** : colorateur syntaxique `MarkdownSyntaxHighlighter` réécrit en **O(L)** (`String.Index` incrémental + `NSCache` borné 256 entrées + 12+ langages : Swift, Python, JS/TS, Rust, Go, C/C++/Metal, SQL, JSON, Shell, HTML/SVG, CSS, YAML), différé sur les longs blocs ouverts pendant le streaming ; support des titres (`#`–`####`), listes, citations, séparateurs, formules LaTeX (`$$...$$` / `\[...\]`), numéros de ligne et bouton **Aperçu**.
- **`TelemetryChartView.swift` & `ChatInspectorView.swift`** : courbe temps réel Swift Charts (`tok/s`), jauge fenêtre de contexte, barre segmentée Mémoire Unifiée (Poids · KV/Cache · Libre), plus réglages complets (`Top-p`, `Min-P`, `Repetition penalty`, `Seed`, `Stop Sequences`, `Structured JSON Mode`).
- **Ergonomie Chat (`LocalChatViewModel.swift`, `ChatTranscriptView.swift`, `ChatComposerView.swift`, `ChatView.swift`)** : sauvegarde espacée à 12 s pendant le streaming, changement de modèle non destructif conservant la conversation, chargement de modèle en bannière non bloquante, auto-ouverture/repliage du bloc Réflexion, nom du modèle réel sur les bulles, barre d’actions au survol sous macOS, bouton « Aller en bas » actif pendant la génération, glisser-déposer + miniatures d’images et saisie anticipée pendant la génération.
- **Correctifs UI** : suppression du `Label` de vitesse dupliqué dans `ModelCenterView.swift` et redirection de `FirstLaunchPresentationView` vers `.discover` dans `ContentView.swift`.

### 6.3 Artifacts Hors-Ligne, Projets, Prompts, JSON Structuré & MCP Local
- **`ArtifactPreviewSheet.swift`** : prévisualisation `WKWebView` isolée hors-ligne (CSP stricte + navigation externe bloquée) pour `html`, `svg` et `mermaid`, avec bascule Aperçu / Source, copie et export.
- **Projets, Épinglage & Prompts (`LocalConversation.swift`, `ContentView.swift`, `CustomPromptLibraryStore.swift`)** : épinglage de conversations, assignation/filtrage par projet dans la barre latérale, et bibliothèque locale de prompts système personnalisés.
- **Sorties JSON structurées (`LocalAPIServer.swift`)** : prise en charge de `response_format` (`json_object` / `json_schema`) et `stop` sur `/v1/chat/completions`, plus mode JSON dans l’inspecteur.
- **Client MCP Local (`LocalMCPClientService.swift`, `AppSettingsView.swift`, `ChatTranscriptView.swift`)** : client JSON-RPC 2.0 opt-in (désactivé par défaut) via stdio (macOS) ou HTTP loopback strict (`127.0.0.1`/`localhost`), test `tools/list`, confirmation explicite avant exécution à effets de bord, et cartes visuelles repliables `<tool_call>` / `<tool_result>`.

---

## 7. Résultats de validation vérifiés

| Contrôle | Commande / Cible | Résultat observé |
|---|---|---|
| Tests unitaires macOS | `xcodebuild -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "platform=macOS" test` | **TEST SUCCEEDED** — 13 suites, **71 cas de test passés** (0 échec, 0 ignoré) |
| Compilation iOS | `xcodebuild -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "generic/platform=iOS Simulator" build` | **BUILD SUCCEEDED** (cibles `Local MLX` + `LocalMLXWidgets`) |
| Compilation Release macOS | `xcodebuild -project "Local MLX.xcodeproj" -scheme "Local MLX (Performance)" -configuration Release -destination "platform=macOS" build` | **BUILD SUCCEEDED** (`-O3`, sans LLDB) |
| Propreté du patch | `git diff --check` | Sortie `0` sans erreur d’espacement |

### Suites de tests couvertes (`Local MLXTests/`)
- `PerformanceAndFeaturesTests` (6 tests : profils M1–M5 & iPhone A16–A19 et budgets adaptatifs wired/cache/prefill, surlignage O(L) 20 000 chars + blocs Markdown riches, décodage `GenerationSettings`, `wiredLimitBytes`, `applyStopSequences`, classification `gemma3_text` vs vision, `response_format` & `stop` API, CRUD `CustomPromptLibraryStore`, codec JSON-RPC `LocalMCPClientService` & garde loopback)
- `LocalToolCallParserTests` (5 tests : parsing `<tool_call>` et suppression des balises, bande passante Apple Silicon & débit théorique, formatage de licence, préréglages API Continue/Cursor/Zed/Claude Code, décodage rétrocompatible `ChatMessageVersion`)
- `SlashCommandParserTests` (8 tests : commandes autonomes et alias, préfixes en ligne `/offthink` et `/onthink`, échappement `//`, commandes inconnues, température `.` / `,`, profils EN/FR, `/keepalive`, autocomplétion)
- `GenerationSettingsTests` (5 tests : bornes, décodage legacy incluant `enableThinking`, persistance, métriques & taux spéculatif)
- `MarkdownMessageParserTests` (4 tests : blocs de code, streaming non fermé, tableaux GFM alignés, coloration syntaxique)
- `LocalAPIServerTests` (3 tests : parseur HTTP, limites taille/chunked, endpoints loopback `GET /v1/models` & `POST /v1/chat/completions` streaming SSE et non-streaming)
- `LocalDocumentWorkspaceStoreTests` (3 tests : cycle de vie & déduplication, classement BM25 & citations de lignes, intégrité & symlinks)
- `iCloudConversationSyncTests` (2 tests : fusion non destructive, synchro sur dossiers isolés)
- `ModelCenterServiceTests` (8 tests : validation d’identifiants Hub, visibilité publique, sélection `downloadFiles`, filtrage snapshots, estimation de tailles, estimation `memoryFit`, enregistrement dans la bibliothèque, extraction quantification/paramètres/RAM)
- `LocalConversationStoreTests`, `LocalDocumentExtractorTests`, `DocumentPromptBuilderTests`, `ModelLibraryRepositoryTests`

### Points non exécutés / nécessitant un appareil physique ou compte Apple configuré
- L’inférence réelle sur modèle Hugging Face téléchargé n’a pas été lancée durant la suite automatisée (conformément aux règles du dépôt).
- Le rendu visuel interactif sur iPhone/Mac physique (Dynamic Island, Live Activity active, widgets avec App Group `group.com.theonoel.LocalMLX` incorporés via la phase *Embed Foundation Extensions* de Xcode Signing & Capabilities) et la synchronisation sur un conteneur iCloud Drive réel nécessitent un appareil configuré avec ces capacités signées.
