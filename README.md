# Local MLX

Application **macOS** et **iOS** native écrite en **Swift 6 / SwiftUI** pour exécuter des modèles de langage (LLM) et modèles vision-langage (VLM) localement sur **Apple Silicon** grâce à `mlx-swift-lm`.

Local MLX privilégie la **confidentialité absolue**, la **vitesse d’inférence locale** et l’**intégration native** avec l’écosystème Apple (Liquid Glass, barre des menus macOS, Dynamic Island / Live Activities, Raccourcis App Intents, Handoff, et synchronisation iCloud opt-in).

---

## Fonctionnalités principales

### Inférence locale & performance MLX
- **Modèles texte et vision (VLM)** exécutés localement via `LLMModelFactory` et `VLMModelFactory` (`mlx-swift-lm` 3.33.0).
- **Profils de performance MLX** (`maxPerformance`, `balanced`, `lowMemory`) gérant dynamiquement `Memory.cacheLimit` en fonction de `GPU.maxRecommendedWorkingSetBytes()`, la taille des blocs de pré-remplissage (`prefill.stepSize`), la fenêtre KV maximale (`maxKVSize`) et la quantification du cache KV (`4 bits` / `8 bits`).
- **Support du décodage spéculatif (`SpeculativeDecodingConfig`)** avec chargement différé et politique mémoire `.recommendedWorkingSet`.
- **Raisonnement & télémétrie** : affichage repliable des traces `.reasoning`, barre de progression de pré-remplissage, streaming coalescé (35 ms), TTFT, vitesse de pré-remplissage (`tok/s`), jetons KV réutilisés, débit de génération et pic mémoire GPU (`Memory.peakMemory`).
- **Benchmark intégré déterministe** (`temperature = 0`, `seed = 42`) sans polluer l’historique de chat.

### Expérience Chat & Documents
- **Interface moderne Liquid Glass** (macOS 26+ / iOS 26+, repli `.ultraThinMaterial` sur versions antérieures), barre latérale avec recherche et conversations récentes, tiroir adaptatif sur iPhone.
- **Palette rapide `Cmd+K`** pour changer de modèle, ouvrir une conversation, lancer un benchmark, appliquer un modèle de prompt ou naviguer.
- **Markdown enrichi** : tableaux GFM (`Grid`), blocs de code avec coloration syntaxique locale (Swift, Python, JS/TS, JSON, Bash/Shell) et bouton **Copier**.
- **Édition et régénération à n’importe quel tour** (embranchement de conversation).
- **Documents & espaces documentaires** : extraction locale PDF (`PDFKit`), images (OCR `Vision` ou pixels vers VLM), texte brut, Markdown et CSV (les formats Office/iWork et les modèles audio MLX ne sont pas pris en charge). Recherche lexicale locale BM25 avec citations exactes de page/ligne/zone.
- **Voix locale** : dictée strictement sur appareil (`requiresOnDeviceRecognition`) et lecture audio via la synthèse vocale système.

### Écosystème Apple & API locale
- **macOS** : `MenuBarExtra` (mémoire GPU, débit, prompt rapide), scène `Settings` native (`Cmd+,`), raccourcis clavier (`Cmd+N`, `Cmd+K`, `Cmd+Shift+M`, `Cmd+Shift+U`, `Cmd+.`), choix d’un dossier personnalisé pour l’historique via signet de sécurité.
- **iOS** : Live Activities & Dynamic Island (`ActivityKit`), navigation compacte iPhone / Split View iPad.
- **Raccourcis (App Intents)** : *Demander à Local MLX*, *Nouvelle conversation*, *Gérer les modèles*.
- **Handoff (`NSUserActivity`)** et liens profonds `localmlx://`.
- **Synchronisation iCloud opt-in** (désactivée par défaut) : fusion non destructive des transcriptions via `NSFileCoordinator` sans jamais envoyer les modèles ni les fichiers locaux.
- **Serveur API HTTP locale optionnel** : éteint par défaut, strictement sur `127.0.0.1` avec jeton Bearer éphémère, compatible OpenAI (`GET /v1/models`, `POST /v1/chat/completions` avec ou sans streaming SSE).

---

## Architecture du dépôt

| Dossier / Fichier | Rôle |
|---|---|
| `Local MLX/Models/` | Types de domaine (`LocalModel`, `LocalConversation`, `ChatMessage`, `GenerationSettings`, `GenerationMetrics`, `DocumentAttachment`, sauvegardes) |
| `Local MLX/Services/` | Moteur `LocalChatEngine`, `LocalChatViewModel`, `AppCoordinator`, dépôts `LocalConversationStore` / `ModelLibraryRepository` / `LocalDocumentWorkspaceStore`, `ModelCenterService`, `LocalAPIServer`, `iCloudConversationSyncService`, `LocalMLXAppIntents`, `LocalMLXLiveActivity`, `LocalMLXWidgetSnapshot` |
| `Local MLX/Views/` | Écrans SwiftUI (`ChatView`, `ChatTranscriptView`, `ChatComposerView`, `MarkdownMessageView`, `CommandPaletteView`, `MenuBarPopoverView`, `ModelLibraryView`, `ModelCenterView`, `DocumentWorkspaceView`, `GenerationSettingsView`, `AppSettingsView`, `LocalAPIServerSettingsView`) |
| `LocalMLXWidgets/` | Extension WidgetKit & Dynamic Island prête à être rattachée dans Xcode |
| `Local MLXTests/` | Tests unitaires Swift Testing (stockage, parseur Markdown, API locale, synchro iCloud, réglages, extraction documentaire) |

---

## Guide rapide des modèles MLX

- **Usage quotidien rapide** : modèles 4-bit `3B` à `8B` (ex. Llama 3.2 3B, Qwen 2.5/3 7B, Gemma) — fluides dès 8 Go de RAM unifiée.
- **Code & raisonnement** : variantes `Coder` ou modèles raisonnants (`<think>` / canaux natifs) avec 16+ Go de RAM recommandés.
- **Vision (VLM)** : modèles explicitement marqués *Vision* et pris en charge par `MLXVLM`.
- **Réseau** : seuls le catalogue Hugging Face et le téléchargement explicite d’un modèle utilisent le réseau ; l’inférence et les documents fonctionnent hors ligne. Le cache de téléchargement Hugging Face peut être inspecté et purgé sans affecter les modèles installés.

---

## Compiler et tester

Prérequis : Mac **Apple Silicon** avec **Xcode 27.2+** (SDK macOS 27.2 / iOS 27.2).

```bash
# Compiler sur macOS
xcodebuild -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "platform=macOS" build

# Lancer la suite de tests macOS
xcodebuild -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "platform=macOS" test

# Compiler pour iOS Simulator
xcodebuild -project "Local MLX.xcodeproj" -scheme "Local MLX" -destination "generic/platform=iOS Simulator" build
```

---

## Licence

Distribué sous licence **MIT** — voir [LICENSE](LICENSE).
