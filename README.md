# Local MLX

Application **macOS** et **iOS** native écrite en **Swift 6 / SwiftUI** pour exécuter des modèles de langage (LLM) et modèles vision-langage (VLM) localement sur **Apple Silicon** grâce à `mlx-swift-lm` (`3.33.0`) et `mlx-swift` (`0.33.1`).

Local MLX privilégie la **confidentialité absolue**, la **vitesse d’inférence locale** et l’**intégration native** avec l’écosystème Apple (**Liquid Glass**, barre des menus macOS, Dynamic Island / Live Activities, Widgets, Raccourcis App Intents, Handoff et synchronisation iCloud opt-in).

---

## Sommaire

- [Fonctionnalités principales](#fonctionnalités-principales)
- [Architecture logicielle](#architecture-logicielle)
- [Fonctionnement interne du moteur haute performance](#fonctionnement-interne-du-moteur-haute-performance)
- [Arborescence du dépôt](#arborescence-du-dépôt)
- [Guide rapide des modèles MLX](#guide-rapide-des-modèles-mlx)
- [Compiler, tester et contribuer](#compiler-tester-et-contribuer)
- [Licence](#licence)

---

## Fonctionnalités principales

### 1. Inférence locale & Performance Apple Silicon / iPhone
- **Modèles texte et vision (VLM)** exécutés localement via `LLMModelFactory` et `VLMModelFactory`, avec détection précise distinguant les modèles texte (`gemma3_text`, `gemma4_text`) des modèles multimodaux.
- **Profils matériels adaptatifs** (`AppleSiliconHardwareProfile`) : détection **M1 à M5** (Base / Pro / Max / Ultra) via `machdep.cpu.brand_string` sur macOS et **iPhone / iPad** (**A16 Bionic, A17 Pro, A18 / A18 Pro, A19 / A19 Pro**, iPad M1/M2/M4) via `hw.machine`.
- **Épinglage mémoire Metal (`WiredMemoryTicket`)**, warm-up silencieux 1 jeton (`warmUpLoadedModel()`), `KVCacheSimple` sans plafond rotatif par défaut sur macOS, et plafonds anti-Jetsam sur iOS.
- **Décodage spéculatif (`SpeculativeDecodingConfig`)** et **benchmark intégré déterministe** (`temperature = 0`, `seed = 42`) mesurant TTFT, débit de pré-remplissage (`tok/s`), débit de génération (`tok/s`) et pic mémoire GPU.
- **Keep-Alive configurable** (`5 min`, `15 min`, `30 min`, `1 h`, `Jamais`) et mode **Réflexion** (`enableThinking`) activable à la volée.

### 2. Expérience Chat, Markdown & Productivité
- **Interface Liquid Glass** (macOS 26+ / iOS 26+, repli `.ultraThinMaterial`), barre latérale avec recherche, **épinglage** et **classement par projet**, et tiroir adaptatif sur iPhone.
- **15 commandes slash interactives** (`/offthink`, `/onthink`, `/new`, `/clear`, `/model`, `/discover`, `/bench`, `/unload`, `/system`, `/temp`, `/profile`, `/keepalive`, `/export`, `/inspector`, `/help`) avec autocomplétion clavier et exécution en préfixe sur un tour (`/offthink <prompt>`).
- **Markdown O(L) & Artifacts hors-ligne** :
  - Coloration syntaxique linéaire `O(L)` avec `NSCache` borné (256 entrées) sur 12+ langages (Swift, Python, JS/TS, Rust, Go, C/C++/Metal, SQL, JSON, Shell, HTML/SVG, CSS, YAML), titres, listes, citations, formules LaTeX (`$$...$$`), tableaux GFM et numéros de ligne.
  - **Prévisualisation d’Artifacts** (`ArtifactPreviewSheet`) dans une `WKWebView` isolée sans accès réseau pour `html`, `svg` et `mermaid`, avec bascule Aperçu / Source et export.
- **Branches de conversation** (`< 1/2 >` sur les réponses régénérées), édition à n’importe quel tour, changement de modèle non destructif et **comparaison A/B côte à côte** (`Cmd+6`).
- **Composer avancé** : glisser-déposer de fichiers/images, miniatures d’images, saisie anticipée pendant la génération, dictée locale (`OnDeviceSpeechInput`) et lecture vocale système.
- **Inspecteur pro (`Cmd+I`) & Télémétrie Swift Charts** : courbe temps réel `tok/s`, jauge de fenêtre de contexte, barre segmentée Mémoire Unifiée (Poids · KV/Cache · Libre), contrôles complets (`Temperature`, `Top-p`, `Min-P`, `Repetition penalty`, `Seed`, `Stop Sequences`, `Structured JSON Mode`) et bibliothèque locale de prompts système (`CustomPromptLibraryStore`).

### 3. Catalogue Hugging Face, Documents, API Locale & MCP
- **Catalogue Découvrir avancé** (`ModelCenterView`) : filtres Texte/Vision, familles, organisations (`mlx-community`, `lmstudio-community`, `Qwen`, `prism-ml`), quantifications, budget taille max, compatibilité RAM, licences (`cardData`), estimation théorique `tok/s`, pagination infinie (tranches de 60 jusqu’à 240) et reprise de téléchargement dans `HubCache`.
- **Documents & RAG local** (`LocalDocumentWorkspaceStore`) : extraction PDF (`PDFKit`), OCR/Vision (`Vision`), texte/Markdown/CSV avec indexation BM25 en mémoire et citations exactes. Appels d’outils `<tool_call>` sur espace documentaire actif.
- **Serveur API OpenAI-compatible** (`LocalAPIServer`) : strictement sur `127.0.0.1` (éteint par défaut), jeton Trousseau (`LocalAPIKeychainStore`), préréglages 1 clic (**Continue**, **Cursor**, **Zed**, **Claude Code**), réutilisation du préfixe KV-cache entre requêtes multi-tours, `stop` sequences et `response_format` (`json_object` / `json_schema`).
- **Client MCP local opt-in** (`LocalMCPClientService`) : JSON-RPC 2.0 via sous-processus `stdio` (macOS) ou HTTP loopback strict (`127.0.0.1` / `localhost`), découverte `tools/list`, confirmation explicite avant exécution à effets de bord, et cartes visuelles `<tool_call>` / `<tool_result>`.

---

## Architecture logicielle

L’application suit une architecture **MVVM + Acteurs Swift 6** avec isolation stricte (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` pour la couche UI, `actor` dédiés pour le moteur MLX, la persistance disque, le serveur HTTP et les outils MCP).

```mermaid
flowchart TD
    UI["Vues SwiftUI (ContentView, ChatView, ModelCenterView, ChatInspectorView)"] --> Coord["AppCoordinator (@MainActor)"]
    Coord --> VM["LocalChatViewModel (@MainActor / @Observable)"]
    Coord --> Lib["LocalModelLibrary & ModelLibraryRepository"]
    Coord --> API["LocalAPIServer (NWListener 127.0.0.1)"]
    Coord --> Sync["iCloudConversationSyncService (opt-in)"]

    VM --> Engine["LocalChatEngine (actor MLX)"]
    VM --> ConvStore["LocalConversationStore (actor JSON)"]
    VM --> DocStore["LocalDocumentWorkspaceStore (actor BM25)"]
    API --> Engine

    Engine --> MLX["mlx-swift-lm (LLMModelFactory / VLMModelFactory / WiredMemoryTicket)"]
    VM --> Shared["LocalMLXShared (Live Activity & WidgetSnapshot App Group)"]
    Shared --> Widgets["LocalMLXWidgets (WidgetKit & Dynamic Island)"]
    Settings["AppSettingsView"] --> MCP["LocalMCPClientService (JSON-RPC stdio / loopback)"]
```

### Séparation des responsabilités
- **Couche État & Coordination (`AppCoordinator`, `LocalChatViewModel`)** : orchestre la navigation, le chargement non bloquant des modèles, la file d’attente de restauration de conversations, la coalescence du streaming (35 ms) et la sauvegarde disque espacée (12 s pendant la génération).
- **Couche Inférence (`LocalChatEngine`)** : possède exclusivement `ModelContainer` et `ChatSession` (non thread-safe). Sérialise `loading`, `generating`, `externalGenerating`, `benchmarking` et `resetting` tout en appliquant `WiredMemoryTicket` et `Memory.cacheLimit`.
- **Couche Données (`LocalConversationStore`, `ModelLibraryRepository`, `CustomPromptLibraryStore`, `LocalDocumentWorkspaceStore`)** : écritures atomiques JSON versionnées, quarantaine des fichiers corrompus, validation de sécurité des dossiers modèles (blocage des liens symboliques) et cache BM25.

---

## Fonctionnement interne du moteur haute performance

1. **Configuration de compilation** : le schéma principal `Local MLX` lance l’application en configuration **`Release`** (`-O3`, sans LLDB ni shader debug Metal) tandis que `TestAction` reste en `Debug` pour les tests unitaires.
2. **Budgets mémoire adaptatifs (`AppleSiliconHardwareProfile`)** :
   - **macOS** : `wired` = `75 %` (`.balanced`) / `85 %` (`.maxPerformance`) de `GPU.maxRecommendedWorkingSetBytes()` ; `cacheLimit` = `70 %` / `85 %` ; `maxKVSize = nil` (`KVCacheSimple`).
   - **iOS (≥ 8 Go RAM / < 8 Go RAM)** : `wired` plafonné à `62 %` / `50 %` et `cacheLimit` à `45 %` / `20 %` avec `maxKVSize` borné (`4 096`–`6 144`) pour éviter les arrêts Jetsam.
3. **Cycle d’inférence sans friction** :
   - `load(...)` initialise `ChatSession` avec les `GenerateParameters` actifs dès le chargement, puis exécute un warm-up 1 jeton sans vider le cache Metal à la sortie.
   - `streamResponse(...)` et `streamExternalCompletion(...)` exécutent la boucle de tokens sous `WiredFixedPolicy`, avec réutilisation de session par préfixe exact pour les appels API consécutifs.
4. **Rendu UI O(L)** :
   - `MarkdownSyntaxHighlighter` parcourt le code en une passe linéaire (`String.Index`) avec mise en cache bornée (`NSCache`), et diffère le surlignage des longs blocs encore ouverts pendant le streaming.

---

## Arborescence du dépôt

| Dossier / Fichier | Rôle |
|---|---|
| `Local MLX/Models/` | Modèles de domaine (`AppleSiliconHardware`, `ChatMessage`, `ChatPromptPresets`, `DocumentAttachment`, `GenerationMetrics`, `GenerationSettings`, `LocalConversation`, `LocalConversationBackup`, `LocalModel`, `LocalToolCall`, `SlashCommand`) |
| `Local MLX/Services/` | Moteur & services (`AppCoordinator`, `LocalChatEngine`, `LocalChatViewModel`, `LocalConversationStore`, `LocalModelLibrary`, `ModelLibraryRepository`, `ModelCenterService`, `ModelSetupAdvisor`, `LocalDocumentExtractor`, `LocalDocumentWorkspaceStore`, `DocumentPromptBuilder`, `GenerationSettingsStore`, `CustomPromptLibraryStore`, `LocalAPIServer`, `LocalMCPClientService`, `LocalMLXAppIntents`, `OnDeviceSpeechInput`, `iCloudConversationSyncService`) |
| `Local MLX/Views/` | Vues SwiftUI (`ChatView`, `ChatTranscriptView`, `ChatComposerView`, `ChatInspectorView`, `MarkdownMessageView`, `ArtifactPreviewSheet`, `TelemetryChartView`, `ModelCenterView`, `ModelComparisonView`, `ModelLibraryView`, `ModelSetupWizardView`, `DocumentWorkspaceView`, `DocumentAttachmentPicker`, `ConversationHistoryView`, `CommandPaletteView`, `MenuBarPopoverView`, `FirstLaunchPresentationView`, `GenerationMetricsView`, `GenerationSettingsView`, `LocalAPIServerSettingsView`, `AppSettingsView`, `ResponseSpeechPlaybackControls`) |
| `LocalMLXShared/` | Modèles partagés App Group (`LocalMLXLiveActivity`, `LocalMLXWidgetSnapshot`) |
| `LocalMLXWidgets/` | Extension WidgetKit & Dynamic Island (`LocalMLXWidgets`, entitlements) |
| `Local MLXTests/` | 13 suites de tests Swift Testing (`PerformanceAndFeaturesTests`, `LocalToolCallParserTests`, `SlashCommandParserTests`, `GenerationSettingsTests`, `MarkdownMessageParserTests`, `LocalAPIServerTests`, `LocalDocumentWorkspaceStoreTests`, `iCloudConversationSyncTests`, `ModelCenterServiceTests`, `LocalConversationStoreTests`, `LocalDocumentExtractorTests`, `DocumentPromptBuilderTests`, `ModelLibraryRepositoryTests`) |
| `stat.md` | Journal d’audit technique détaillé et résultats de validation |

---

## Guide rapide des modèles MLX

- **Usage quotidien rapide** : modèles 4-bit `2B` à `8B` (ex. Qwen 3 4B/8B, Gemma 2/3/4, Llama 3.2 3B) — fluides dès 8 Go de RAM unifiée.
- **Code & raisonnement** : variantes `Coder` ou modèles raisonnants (`<think>` / canaux natifs) avec 16–24+ Go de RAM recommandés.
- **Vision (VLM)** : modèles explicitement marqués *Vision* et pris en charge par `MLXVLM`.
- **Confidentialité réseau** : seuls la recherche/téléchargement Hugging Face (et les serveurs MCP locaux opt-in si configurés) utilisent des appels réseau ; l’inférence, les documents et l’historique fonctionnent 100 % hors ligne.

---

## Compiler, tester et contribuer

Prérequis : Mac **Apple Silicon** avec **Xcode 27.2+** (SDK macOS 27.2 / iOS 27.2).

```bash
# Compiler sur macOS (Release Performance par défaut)
xcodebuild -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "platform=macOS" build

# Lancer la suite de tests macOS (13 suites)
xcodebuild -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "platform=macOS" test

# Compiler pour iOS Simulator (inclut LocalMLXWidgets)
xcodebuild -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "generic/platform=iOS Simulator" build
```

Consultez [CONTRIBUTING.md](CONTRIBUTING.md) et [SECURITY.md](SECURITY.md) pour contribuer.

---

## Licence

Distribué sous licence **MIT** — voir [LICENSE](LICENSE).
