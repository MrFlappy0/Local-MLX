/* ==========================================================================
   Local MLX Website — Theme, EN/FR Localization, Tour, Profile Explorer & Lightbox
   ========================================================================== */

(() => {
  "use strict";

  const STORAGE_LANG = "local-mlx-lang";
  const STORAGE_THEME = "local-mlx-theme";

  const I18N = {
    en: {
      _meta: {
        home: {
          title: "Local MLX — Private Apple Silicon AI Workspace for macOS & iOS",
          desc: "Run local LLMs and VLMs natively on Apple Silicon across macOS 27.0+ and iOS/iPadOS 27.0+ with MLX Swift, Swift Charts telemetry, hybrid RAG, zero-script Skills, explicit-approval MCP, and opt-in iCloud Drive sync."
        },
        docs: {
          title: "Documentation — Local MLX",
          desc: "Complete guide to installing, configuring, benchmarking, and extending Local MLX across macOS 27.0+ and iOS/iPadOS 27.0+."
        },
        privacy: {
          title: "Privacy & Security Policy — Local MLX",
          desc: "How Local MLX keeps AI inference, documents, API keys, and optional iCloud Drive conversation sync strictly private across macOS and iOS."
        }
      },
      "common.skip": "Skip to main content",
      "common.langGroup": "Language",
      "common.themeToggle": "Switch color theme",
      "common.menuOpen": "Open menu",
      "common.menuClose": "Close menu",
      "common.mobileNav": "Mobile navigation",
      "common.github": "GitHub",
      "nav.aria": "Primary navigation",
      "nav.tour": "Workspace",
      "nav.profiles": "Apple Silicon",
      "nav.features": "Capabilities",
      "nav.privacySync": "Privacy & Sync",
      "nav.benchmarks": "Benchmarks",
      "nav.docs": "Docs",
      "nav.privacy": "Privacy",
      "hero.eyebrow": "macOS 27.0+ & iOS / iPadOS 27.0+ · Apple Silicon · Swift 6",
      "hero.title": "Private local AI built natively for Apple Silicon.",
      "hero.subtitle": "Run quantized MLX language and vision models directly on unified memory—with live Metal telemetry, hybrid on-device RAG, zero-script Markdown Skills, explicit-approval MCP integrations, and a 127.0.0.1 OpenAI API.",
      "hero.ctaDocs": "Read Documentation",
      "hero.ctaGithub": "View on GitHub",
      "hero.meta1": "Xcode 27.3 · Swift 6 Strict Concurrency",
      "hero.meta2": "100% Local Inference & Document RAG",
      "hero.meta3": "MIT License · Zero Analytics",
      "hero.imgAlt": "Local MLX chat interface showing unloaded conversation history and inline model recovery banner",
      "tour.zoomAria": "Open screenshot preview in lightbox",
      "tour.kicker": "Workspace Tour",
      "tour.title": "Every stage of local inference, designed clearly.",
      "tour.subtitle": "Inspect model-independent conversations, live Metal telemetry, Hugging Face pre-checks, sub-1% download precision, and sandboxed Markdown Skills.",
      "tour.tablistAria": "Workspace screens",
      "tour.tabChat": "Chat Lifecycle",
      "tour.tabTelemetry": "Metal Telemetry",
      "tour.tabCatalog": "HF Catalog",
      "tour.tabDownloads": "Download Stages",
      "tour.tabSkills": "Skills Center",
      "tour.expand": "Inspect Full Resolution",
      "profiles.kicker": "Apple Silicon Hardware Tuning",
      "profiles.title": "Five adaptive profiles calibrated to Unified Memory.",
      "profiles.subtitle": "Automatic mode inspects physical RAM, Metal working set ceilings, thermal state, and Low Power Mode to keep inference responsive without memory pressure.",
      "profiles.tablistAria": "MLX performance profiles",
      "profiles.auto": "Automatic",
      "profiles.energy": "Energy Efficient",
      "profiles.balanced": "Balanced",
      "profiles.max": "Maximum Performance",
      "profiles.low": "Low Memory",
      "profiles.labelThermal": "Thermal Adaptation",
      "profiles.labelMemory": "Memory Budget Policy",
      "profiles.labelSlash": "Slash Command",
      "profiles.labelTarget": "Recommended Workload",
      "cap.kicker": "Core Architecture",
      "cap.title": "Built for depth without cloud dependencies.",
      "cap.subtitle": "Every subsystem respects Swift 6 actor boundaries, local file privacy, and predictable hardware limits.",
      "cap.ragTitle": "Document Workspaces & Hybrid RAG",
      "cap.ragDesc": "PDFKit page parsing, Apple Vision OCR, and BM25 + NaturalLanguage vector retrieval with deterministic SHA-256 chunk caches and symlink rejection.",
      "cap.skillsTitle": "10 Built-In Markdown Skills",
      "cap.skillsDesc": "Seven categories capped at a 12,000-character (~3,000-token) context budget. ZIP pre-scans block symlinks and executable scripts are never executed.",
      "cap.mcpTitle": "MCP & Native Tools",
      "cap.mcpDesc": "3 native tools plus 8 disabled-by-default presets. npx/uvx stdio on macOS, loopback HTTP on macOS/iOS, and explicit per-call Allow Once approval.",
      "cap.apiTitle": "Loopback 127.0.0.1 API",
      "cap.apiDesc": "Local OpenAI-compatible HTTP/1.1 endpoint with optional Keychain Bearer token, 30 req/min sliding window limit, and serialized turn execution.",
      "cap.voiceTitle": "On-Device Speech & Widgets",
      "cap.voiceDesc": "Offline dictation and response playback, Handoff, CoreSpotlight indexing, 16 slash commands, and WidgetKit + iOS Live Activity telemetry.",
      "cap.i18nTitle": "Bilingual EN / FR Interface",
      "cap.i18nDesc": "1,411 main app keys and 17 widget strings translated cleanly between English and French with live in-app switching across every view.",
      "priv.kicker": "Privacy & iCloud Drive Sync",
      "priv.title": "Explicit boundaries between iCloud Drive and local storage.",
      "priv.subtitle": "iCloud Drive sync (iCloud.com.theonoel.LocalMLX) is opt-in and replicates conversation history only. Heavy assets, secrets, and computation stay strictly on device.",
      "priv.colData": "Data Category",
      "priv.colScope": "Storage Boundary",
      "priv.colDetail": "Details",
      "priv.r1a": "Conversations, Branches & Prompts",
      "priv.r1b": "Titles, pinned flags, projects, custom system prompts, 90-day deletion tombstones, and non-destructive conflict copies.",
      "priv.r2a": "MLX Model Weights & Hub Cache",
      "priv.r2b": "Weights and Hugging Face safetensors remain local to avoid cloud quota bloat and external transfers.",
      "priv.r3a": "Document Workspaces & Embeddings",
      "priv.r3b": "Extracted PDF text, Vision OCR output, and cached SHA-256 vectors never leave the local app container.",
      "priv.r4a": "API Tokens, MCP Secrets & Inference",
      "priv.r4b": "Bearer keys live in Apple Keychain; MLX token generation runs locally with zero telemetry or tracking.",
      "priv.scopeOptIn": "Opt-In iCloud Drive",
      "priv.scopeLocal": "Strictly On-Device",
      "priv.note": "Both app and widget extensions include verified PrivacyInfo.xcprivacy manifests (NSPrivacyTracking = false).",
      "priv.noteLink": "Read full Privacy Policy",
      "bench.kicker": "Transparent Telemetry",
      "bench.title": "Debug harness vs. Release execution on Apple M5 Pro.",
      "bench.subtitle": "Local MLX distinguishes controlled Debug (-Onone) XCTest / Swift Testing runs from Release (-O) performance—no cherry-picked numbers.",
      "bench.colModel": "Model (4-bit)",
      "bench.colCond": "Condition & Build",
      "bench.colDecode": "Decode Speed",
      "bench.colPrefill": "Prefill / Latency",
      "bench.colMem": "Peak Metal RAM",
      "bench.c1": "Controlled Harness · Debug (-Onone) · Balanced (seed 42)",
      "bench.c2": "Controlled Harness · Debug (-Onone) · Max Perf (seed 42)",
      "bench.peak": "(28.8 peak)",
      "bench.c3": "Observed Release App (-O) · Sustained 1,024 tok",
      "bench.c4": "Observed Release App (-O) · Sustained 1,024 tok",
      "bench.note": "Observed on an Apple M5 Pro (24 GB Unified Memory). Always select Release (-O) when evaluating MLX GPU throughput.",
      "bench.noteLink": "See benchmark commands",
      "footer.copy": "Local MLX · Native Apple Silicon AI Workspace · MIT License · Théo Noël (@MrFlappy0)",
      "footer.home": "Overview",
      "lightbox.prev": "Previous screenshot",
      "lightbox.next": "Next screenshot",
      "lightbox.close": "Close preview",

      /* Docs Page */
      "docs.kicker": "Documentation",
      "docs.title": "Local MLX Technical Reference",
      "docs.subtitle": "Everything needed to run local MLX models, organize Document Workspaces, author sandboxed Markdown Skills, connect loopback MCP bridges, and run deterministic Release benchmarks.",
      "docs.tocAria": "Documentation sections",
      "docs.tocTitle": "On This Page",
      "docs.tocReq": "Requirements & Targets",
      "docs.tocModels": "Model Catalog & Downloads",
      "docs.tocCmd": "16 Slash Commands",
      "docs.tocRag": "Document Workspaces (RAG)",
      "docs.tocSkills": "Markdown Skills Format",
      "docs.tocMcp": "MCP & Local API",
      "docs.tocBench": "Benchmarks & Build",
      "docs.reqH": "1. Requirements & Platform Targets",
      "docs.reqP": "Local MLX targets Apple Silicon Macs, iPads, and iPhones exclusively. Build settings enforce Swift 6 strict concurrency and disable visionOS / Apple Vision Pro compatibility.",
      "docs.reqL1": "Operating Systems: macOS 27.0+ and iOS / iPadOS 27.0+ (Apple Silicon M-series and A-series).",
      "docs.reqL2": "Toolchain: Xcode 27.3, Swift 6.0 (SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor), scheme Local MLX.",
      "docs.reqL3": "Settings Structure: 9 organized sections (General, Chat & Generation, Performance, Models & Storage, iCloud Sync, Skills, MCP & Integrations, Local API, Privacy & About).",
      "docs.modH": "2. Hugging Face Catalog & Library",
      "docs.modP": "Search and filter compatible MLX text (LLMModelFactory) and vision-language (VLMModelFactory) models by architecture, quantization precision (4-bit, 8-bit, FP16/BF16), and memory estimate.",
      "docs.modL1": "Estimates Only: Repository pre-checks validate config.json, tokenizer files, and .safetensors weight entries. Loadability is guaranteed only when MLX loads the model on your device.",
      "docs.modL2": "Byte-Weighted Progress: Real-time transfer aggregation shows sub-1% fractions (0.3%), smoothed transfer speeds, ETA, and clean stage transitions with cancel/retry caching via HubCache.",
      "docs.modL3": "Lazy Loading: Browsing conversation history or switching threads never allocates GPU memory until you send or regenerate a message.",
      "docs.cmdH": "3. Interactive Slash Commands (16 Built-In)",
      "docs.cmdP": "Type / in the chat composer to inspect or trigger built-in commands quickly:",
      "docs.cmdCol1": "Command",
      "docs.cmdCol2": "Arguments",
      "docs.cmdCol3": "Behavior",
      "docs.cModel": "Show active model or switch installed model",
      "docs.cDiscover": "Open Hugging Face Model Center",
      "docs.cProfile": "Switch Apple Silicon performance profile and reload if active",
      "docs.cTemp": "Override sampling temperature",
      "docs.cThink": "Enable or disable reasoning trace mode",
      "docs.cSystem": "Update or clear per-conversation system prompt",
      "docs.cSkill": "Attach, toggle, or clear an active Markdown skill",
      "docs.cKeep": "Set auto-unload idle timer",
      "docs.cBench": "Run quick speed and memory benchmark on active model",
      "docs.cInsp": "Toggle Chat Inspector telemetry panel",
      "docs.cExport": "Export active transcript to Markdown",
      "docs.cUnload": "Release loaded model weights from Metal memory",
      "docs.cNew": "Start a fresh conversation or reset active turn state",
      "docs.cHelp": "Display interactive slash command reference",
      "docs.ragH": "4. Document Workspaces & Hybrid On-Device RAG",
      "docs.ragP": "Create named Document Workspaces combining PDFs, Markdown docs, source files, plain text, and images without uploading content to external vector databases.",
      "docs.ragL1": "PDF extraction processes pages inside autoreleasepool blocks with task cancellation checks; scanned documents and attached images pass through local Apple Vision OCR.",
      "docs.ragL2": "Hybrid ranking combines keyword BM25 with NaturalLanguage semantic similarity backed by deterministic SHA-256 cached chunk vectors.",
      "docs.ragL3": "Symbolic links are rejected at ingest to keep app sandbox boundaries strict.",
      "docs.skH": "5. Markdown Skills Format & Security",
      "docs.skP": "Local MLX includes 10 built-in skills across 7 categories (Development, Writing, Research, Analysis, Planning, Productivity, Custom) and imports Markdown, folder, ZIP, and GitHub skills within a 12,000-character (~3,000-token) prompt budget.",
      "docs.skL1": "Zero Script Execution: Executable extensions (.sh, .py, .js, .swift, etc.) are ignored and never executed.",
      "docs.skL2": "Bounded Archive Pre-Scan: ZIP imports reject symlinks and path traversal, capped at 5 MiB total size, 60 archive entries, and 512 KB per reference file (.md, .markdown, .txt, .json, .yaml, .yml).",
      "docs.skL3": "GitHub Fetch Guard: Blocks HTTP redirects and limits raw Markdown previews to 512 KB.",
      "docs.mcpH": "6. MCP Integrations & Loopback Local API",
      "docs.mcpP": "Combine 3 native capabilities (PDFKit & Vision OCR, Document Workspaces, Speech Input) with 8 disabled-by-default MCP presets and a local OpenAI-compatible HTTP endpoint.",
      "docs.mcpL1": "MCP Sandboxing: On macOS, stdio subprocesses allow only npx and uvx. Across macOS and iOS, HTTP/SSE bridges bind strictly to loopback (127.0.0.1 / localhost / [::1]) with redirects blocked and a 2 MB response limit.",
      "docs.mcpL2": "Mandatory Tool Approval: Every tool call triggers an inline permission banner requiring explicit Allow Once or Decline confirmation.",
      "docs.mcpL3": "Local API Guardrails: Binds only to 127.0.0.1 (configurable port 1–65535) with Keychain Bearer auth, 30 req/min rate limit, single-flight serialization, and a 300-second turn timeout.",
      "docs.bnH": "7. Benchmarks & Building From Source",
      "docs.bnP": "Run the 138 Swift Testing cases (18 suites) on macOS or verify the iOS Simulator build from Terminal with Xcode 27.3:",

      /* Privacy Page */
      "pol.kicker": "Privacy & Security",
      "pol.title": "Local-First Privacy Policy",
      "pol.subtitle": "Local MLX collects zero analytics, contains zero third-party ad or tracking SDKs, and keeps model inference, documents, OCR, and secrets strictly on your Apple devices.",
      "pol.tocAria": "Privacy sections",
      "pol.tocLocal": "1. On-Device Execution",
      "pol.tocCloud": "2. Opt-In iCloud Drive Sync",
      "pol.tocNet": "3. Network Connections",
      "pol.tocSec": "4. Skills, MCP & API Controls",
      "pol.tocManifest": "5. PrivacyInfo Manifests",
      "pol.locH": "1. On-Device Execution & Data Collection",
      "pol.locP": "Local MLX executes all language and vision-language models directly on your Apple Silicon CPU, GPU, and Neural Engine via mlx-swift-lm. Prompts, conversation transcripts, attached images, PDFs, speech dictation audio, and retrieval embeddings are never sent to the developer or any third-party inference cloud.",
      "pol.locL1": "Zero Telemetry or Crash Trackers: No behavioral analytics, advertising identifiers, or remote logging endpoints exist anywhere in the codebase.",
      "pol.locL2": "Local Storage Integrity: Corrupted conversation or skill files are automatically isolated into a local Quarantine folder without silently discarding user files.",
      "pol.locL3": "On-Device Speech & OCR: Speech recognition (OnDeviceSpeechInput) enforces on-device recognition without network fallback, and Vision OCR processes pages locally.",
      "pol.cldH": "2. Opt-In iCloud Drive Sync (iCloud.com.theonoel.LocalMLX)",
      "pol.cldP": "Conversation sync across your Apple devices uses your private iCloud Drive container only when explicitly enabled in Settings > iCloud Sync. You control enabling or pausing sync at any time.",
      "pol.netH": "3. Explicit Outbound Network Activity",
      "pol.netP": "Outside Apple's private iCloud Drive sync, Local MLX makes network requests strictly when initiated by you:",
      "pol.netL1": "Hugging Face Catalog & Downloads: Browsing metadata and downloading safetensors model snapshots to your local cache.",
      "pol.netL2": "GitHub Skill Import: Fetching a user-specified raw Markdown file up to 512 KB with HTTP redirects disabled.",
      "pol.netL3": "Local MCP Bridges & API Server: Strictly bounded to loopback hosts (127.0.0.1, localhost, [::1]).",
      "pol.netL4": "Web Search (off until you turn it on): Search words go to DuckDuckGo or Wikipedia, or to the SearXNG server, Brave Search or Tavily account you configure, and the device downloads the pages it reads.",
      "pol.secH": "4. Security Controls for Skills, MCP & Sandbox",
      "pol.secL1": "Skills Center: Imports inspect Markdown text only, reject ZIP symlinks and path traversal, and strip executable scripts without ever running them.",
      "pol.secL2": "MCP Integrations: All 8 presets default to disabled; macOS stdio commands require npx or uvx; every tool invocation requires one-time user approval.",
      "pol.secL3": "Widget & App Sandbox: Primary app and WidgetKit targets run inside Apple App Sandbox sharing App Group group.com.theonoel.LocalMLX only for read-only widget telemetry and intent triggers.",
      "pol.manH": "5. Verified Apple Privacy Manifests",
      "pol.manP": "Both targets (Local MLX and LocalMLXWidgets) declare NSPrivacyTracking = false, an empty tracking domain list, zero collected data types, and explicit required-reason API declarations (File Timestamp, User Defaults, Disk Space, System Boot Time), alongside ITSAppUsesNonExemptEncryption = NO.",
      "pol.contact": "Questions or vulnerability disclosures can be submitted via GitHub Security Advisories at"
    },

    fr: {
      _meta: {
        home: {
          title: "Local MLX — Espace IA local sur Apple Silicon pour macOS et iOS",
          desc: "Exécutez des modèles LLM et VLM localement sur Apple Silicon sous macOS 27.0+ et iOS/iPadOS 27.0+ avec MLX Swift, télémétrie Swift Charts, RAG hybride, Skills Markdown sans script, MCP à validation explicite et synchro iCloud Drive optionnelle."
        },
        docs: {
          title: "Documentation — Local MLX",
          desc: "Guide complet pour installer, configurer, mesurer et étendre Local MLX sur macOS 27.0+ et iOS/iPadOS 27.0+."
        },
        privacy: {
          title: "Confidentialité et sécurité — Local MLX",
          desc: "Comment Local MLX conserve l'inférence, les documents, les clés API et la synchronisation iCloud Drive optionnelle strictement privés."
        }
      },
      "common.skip": "Aller au contenu principal",
      "common.langGroup": "Langue",
      "common.themeToggle": "Changer de thème visuel",
      "common.menuOpen": "Ouvrir le menu",
      "common.menuClose": "Fermer le menu",
      "common.mobileNav": "Navigation mobile",
      "common.github": "GitHub",
      "nav.aria": "Navigation principale",
      "nav.tour": "Espace de travail",
      "nav.profiles": "Apple Silicon",
      "nav.features": "Capacités",
      "nav.privacySync": "Confidentialité & iCloud",
      "nav.benchmarks": "Benchmarks",
      "nav.docs": "Documentation",
      "nav.privacy": "Confidentialité",
      "hero.eyebrow": "macOS 27.0+ & iOS / iPadOS 27.0+ · Apple Silicon · Swift 6",
      "hero.title": "L’IA locale privée conçue nativement pour Apple Silicon.",
      "hero.subtitle": "Exécutez des modèles MLX texte et vision directement en mémoire unifiée — avec télémétrie Metal en direct, RAG hybride sur l’appareil, Skills Markdown sans script, MCP à confirmation explicite et API OpenAI sur 127.0.0.1.",
      "hero.ctaDocs": "Lire la documentation",
      "hero.ctaGithub": "Voir sur GitHub",
      "hero.meta1": "Xcode 27.3 · Concurrence stricte Swift 6",
      "hero.meta2": "Inférence et RAG documentaire 100 % locaux",
      "hero.meta3": "Licence MIT · Zéro télémétrie",
      "hero.imgAlt": "Interface de discussion Local MLX affichant un historique lisible sans modèle chargé et une bannière d’état claire",
      "tour.zoomAria": "Agrandir la capture d’écran",
      "tour.kicker": "Visite de l’application",
      "tour.title": "Chaque étape de l’inférence locale, pensée avec clarté.",
      "tour.subtitle": "Explorez les discussions indépendantes du modèle, la télémétrie Metal en direct, les pré-vérifications Hugging Face, la progression sous 1 % et les Skills sécurisés.",
      "tour.tablistAria": "Écrans de l’espace de travail",
      "tour.tabChat": "Cycle du chat",
      "tour.tabTelemetry": "Télémétrie Metal",
      "tour.tabCatalog": "Catalogue HF",
      "tour.tabDownloads": "Téléchargements",
      "tour.tabSkills": "Centre Skills",
      "tour.expand": "Inspecter en pleine définition",
      "profiles.kicker": "Optimisation Apple Silicon",
      "profiles.title": "Cinq profils adaptatifs calibrés pour la mémoire unifiée.",
      "profiles.subtitle": "Le mode Automatique analyse la RAM physique, les plafonds Metal, l’état thermique et le mode économie d’énergie pour éviter toute saturation mémoire.",
      "profiles.tablistAria": "Profils de performance MLX",
      "profiles.auto": "Automatique",
      "profiles.energy": "Économe en énergie",
      "profiles.balanced": "Équilibré",
      "profiles.max": "Performances maximales",
      "profiles.low": "Mémoire réduite",
      "profiles.labelThermal": "Adaptation thermique",
      "profiles.labelMemory": "Politique mémoire",
      "profiles.labelSlash": "Commande slash",
      "profiles.labelTarget": "Usage recommandé",
      "cap.kicker": "Architecture centrale",
      "cap.title": "Pensé en profondeur, sans dépendance cloud.",
      "cap.subtitle": "Chaque sous-système respecte l’isolation Swift 6, la confidentialité locale et des limites matérielles explicites.",
      "cap.ragTitle": "Espaces documentaires & RAG hybride",
      "cap.ragDesc": "Extraction PDFKit, OCR Apple Vision et recherche BM25 + NaturalLanguage avec cache SHA-256 déterministe et rejet des liens symboliques.",
      "cap.skillsTitle": "10 Skills Markdown intégrés",
      "cap.skillsDesc": "Sept catégories plafonnées à 12 000 caractères (~3 000 jetons). L’analyse ZIP bloque les liens symboliques et aucun script n’est exécuté.",
      "cap.mcpTitle": "MCP & Outils natifs",
      "cap.mcpDesc": "3 outils natifs et 8 préréglages désactivés par défaut. npx/uvx sur macOS, HTTP loopback sur macOS/iOS et confirmation requise à chaque appel.",
      "cap.apiTitle": "API locale 127.0.0.1",
      "cap.apiDesc": "Point d’accès HTTP/1.1 compatible OpenAI avec jeton Bearer dans le Trousseau Apple, limite de 30 req/min et exécution sérialisée.",
      "cap.voiceTitle": "Voix locale & Widgets",
      "cap.voiceDesc": "Dictée hors ligne et lecture vocale, Handoff, indexation CoreSpotlight, 16 commandes slash et widgets WidgetKit + Live Activity iOS.",
      "cap.i18nTitle": "Interface bilingue EN / FR",
      "cap.i18nDesc": "1 411 clés applicatives et 17 chaînes de widgets traduites entre l’anglais et le français avec bascule instantanée dans toute l’interface.",
      "priv.kicker": "Confidentialité & iCloud Drive",
      "priv.title": "Frontières claires entre iCloud Drive et stockage local.",
      "priv.subtitle": "La synchronisation iCloud Drive (iCloud.com.theonoel.LocalMLX) est optionnelle et ne réplique que les échanges. Poids, secrets et calculs restent sur l’appareil.",
      "priv.colData": "Catégorie de données",
      "priv.colScope": "Périmètre de stockage",
      "priv.colDetail": "Détails",
      "priv.r1a": "Conversations, branches & prompts",
      "priv.r1b": "Titres, épingles, projets, prompts système personnalisés, marqueurs de suppression 90 jours et copies de conflit sans perte.",
      "priv.r2a": "Poids MLX & cache Hugging Face",
      "priv.r2b": "Les poids et fichiers safetensors restent strictement locaux pour préserver votre quota et votre confidentialité.",
      "priv.r3a": "Espaces documentaires & vecteurs",
      "priv.r3b": "Le texte PDF extrait, les résultats OCR Vision et les vecteurs SHA-256 ne quittent jamais le conteneur local.",
      "priv.r4a": "Jetons API, secrets MCP & inférence",
      "priv.r4b": "Les clés Bearer résident dans le Trousseau Apple ; la génération MLX s’exécute localement sans aucune télémétrie.",
      "priv.scopeOptIn": "iCloud Drive optionnel",
      "priv.scopeLocal": "Strictement sur l’appareil",
      "priv.note": "L’application et l’extension widget incluent les manifestes PrivacyInfo.xcprivacy vérifiés (NSPrivacyTracking = false).",
      "priv.noteLink": "Lire la politique complète",
      "bench.kicker": "Mesures transparentes",
      "bench.title": "Harnais Debug vs. exécution Release sur Apple M5 Pro.",
      "bench.subtitle": "Local MLX distingue rigoureusement les tests contrôlés Debug (-Onone) de l’exécution Release (-O) — aucun chiffre artificiel.",
      "bench.colModel": "Modèle (4-bit)",
      "bench.colCond": "Conditions & Compilation",
      "bench.colDecode": "Vitesse de décodage",
      "bench.colPrefill": "Pré-remplissage / Latence",
      "bench.colMem": "Pic mémoire Metal",
      "bench.c1": "Harnais contrôlé · Debug (-Onone) · Équilibré (graine 42)",
      "bench.c2": "Harnais contrôlé · Debug (-Onone) · Perf. max (graine 42)",
      "bench.peak": "(28,8 pic)",
      "bench.c3": "Application Release (-O) observée · 1 024 jetons soutenus",
      "bench.c4": "Application Release (-O) observée · 1 024 jetons soutenus",
      "bench.note": "Mesuré sur Apple M5 Pro (24 Go de mémoire unifiée). Utilisez la configuration Release (-O) pour évaluer le débit GPU MLX.",
      "bench.noteLink": "Voir les commandes de benchmark",
      "footer.copy": "Local MLX · Espace IA natif Apple Silicon · Licence MIT · Théo Noël (@MrFlappy0)",
      "footer.home": "Accueil",
      "lightbox.prev": "Capture précédente",
      "lightbox.next": "Capture suivante",
      "lightbox.close": "Fermer l’aperçu",

      /* Docs Page */
      "docs.kicker": "Documentation",
      "docs.title": "Référence technique Local MLX",
      "docs.subtitle": "Tout le nécessaire pour exécuter vos modèles MLX locaux, organiser vos espaces documentaires, créer des Skills Markdown sécurisés, connecter MCP et mesurer en Release.",
      "docs.tocAria": "Sections de la documentation",
      "docs.tocTitle": "Sur cette page",
      "docs.tocReq": "Prérequis & Cibles",
      "docs.tocModels": "Catalogue & Téléchargements",
      "docs.tocCmd": "16 Commandes slash",
      "docs.tocRag": "Espaces documentaires (RAG)",
      "docs.tocSkills": "Format Markdown Skills",
      "docs.tocMcp": "MCP & API locale",
      "docs.tocBench": "Benchmarks & Compilation",
      "docs.reqH": "1. Prérequis et plateformes cibles",
      "docs.reqP": "Local MLX cible exclusivement les Mac, iPad et iPhone Apple Silicon. Le projet impose la concurrence stricte Swift 6 et désactive la compatibilité visionOS / Apple Vision Pro.",
      "docs.reqL1": "Systèmes requis : macOS 27.0+ et iOS / iPadOS 27.0+ (puces Apple Silicon M et A).",
      "docs.reqL2": "Chaîne d’outils : Xcode 27.3, Swift 6.0 (SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor), schéma Local MLX.",
      "docs.reqL3": "Organisation des Réglages : 9 sections (Général, Chat et génération, Performances, Modèles et stockage, Synchronisation iCloud, Compétences, MCP et intégrations, API locale, Confidentialité et à propos).",
      "docs.modH": "2. Catalogue Hugging Face et bibliothèque",
      "docs.modP": "Recherchez et filtrez les modèles texte (LLMModelFactory) et vision-langage (VLMModelFactory) selon l’architecture, la quantification (4-bit, 8-bit, FP16/BF16) et l’estimation mémoire.",
      "docs.modL1": "Estimations uniquement : les pré-vérifications contrôlent config.json, le tokenizer et les poids .safetensors. La chargeabilité réelle dépend du chargement MLX sur votre appareil.",
      "docs.modL2": "Progression pondérée par octet : affichage précis sous 1 % (0,3 %), débit lissé, temps restant et étapes séparées avec annulation/reprise HubCache.",
      "docs.modL3": "Chargement paresseux : consulter l’historique n’alloue aucune mémoire GPU tant qu’aucune génération n’est lancée.",
      "docs.cmdH": "3. Commandes slash interactives (16 intégrées)",
      "docs.cmdP": "Saisissez / dans la zone de message pour afficher ou exécuter les commandes intégrées :",
      "docs.cmdCol1": "Commande",
      "docs.cmdCol2": "Paramètres",
      "docs.cmdCol3": "Action",
      "docs.cModel": "Afficher le modèle actif ou changer de modèle installé",
      "docs.cDiscover": "Ouvrir le catalogue Hugging Face",
      "docs.cProfile": "Changer le profil Apple Silicon et recharger si actif",
      "docs.cTemp": "Ajuster la température d’échantillonnage",
      "docs.cThink": "Activer ou masquer le raisonnement du modèle",
      "docs.cSystem": "Définir ou effacer le prompt système de la discussion",
      "docs.cSkill": "Attacher, basculer ou retirer un Skill Markdown actif",
      "docs.cKeep": "Régler le délai avant déchargement automatique",
      "docs.cBench": "Lancer un benchmark rapide de débit et mémoire",
      "docs.cInsp": "Afficher ou masquer l’inspecteur télémétrique",
      "docs.cExport": "Exporter la conversation active au format Markdown",
      "docs.cUnload": "Libérer les poids du modèle de la mémoire Metal",
      "docs.cNew": "Créer une nouvelle discussion ou réinitialiser le tour",
      "docs.cHelp": "Afficher l’aide interactive des commandes slash",
      "docs.ragH": "4. Espaces documentaires et RAG hybride local",
      "docs.ragP": "Regroupez PDF, fichiers Markdown, code source, texte et images dans des espaces locaux sans envoyer de contenu vers des bases vectorielles externes.",
      "docs.ragL1": "L’extraction PDF utilise autoreleasepool avec gestion d’annulation ; les pages scannées et images passent par l’OCR Apple Vision sur l’appareil.",
      "docs.ragL2": "Le classement hybride combine BM25 et similarité sémantique NaturalLanguage avec vecteurs SHA-256 mis en cache.",
      "docs.ragL3": "Les liens symboliques sont rejetés à l’import afin de préserver les frontières du bac à sable.",
      "docs.skH": "5. Format Markdown Skills et sécurité",
      "docs.skP": "Local MLX fournit 10 Skills intégrés dans 7 catégories (Développement, Rédaction, Recherche, Analyse, Planification, Productivité, Personnalisé) et importe fichiers Markdown, dossiers, ZIP ou dépôts GitHub dans une limite de 12 000 caractères (~3 000 jetons).",
      "docs.skL1": "Zéro exécution de script : les extensions exécutables (.sh, .py, .js, .swift, etc.) sont détectées, ignorées et jamais exécutées.",
      "docs.skL2": "Pré-analyse ZIP bornée : rejet des liens symboliques et traversées de chemin, plafond de 5 Mio, 60 entrées maximum et 512 Ko par fichier annexe (.md, .markdown, .txt, .json, .yaml, .yml).",
      "docs.skL3": "Import GitHub isolé : redirections HTTP bloquées et téléchargement Markdown limité à 512 Ko.",
      "docs.mcpH": "6. Intégrations MCP et API locale loopback",
      "docs.mcpP": "Combinez 3 outils natifs (PDFKit & OCR Vision, Espaces documentaires, Dictée vocale) avec 8 préréglages MCP désactivés par défaut et une API HTTP compatible OpenAI.",
      "docs.mcpL1": "Bac à sable MCP : sur macOS, les sous-processus stdio n’autorisent que npx et uvx. Sur macOS et iOS, le transport HTTP/SSE est restreint à 127.0.0.1 / localhost / [::1] sans redirection avec plafond de 2 Mo.",
      "docs.mcpL2": "Validation manuelle obligatoire : chaque appel d’outil affiche une bannière demandant d’autoriser une fois ou de refuser.",
      "docs.mcpL3": "Sécurité API locale : écoute uniquement sur 127.0.0.1 (port 1–65535), jeton Bearer dans le Trousseau Apple, limite 30 req/min, exécution sérialisée et expiration 300 s.",
      "docs.bnH": "7. Benchmarks et compilation depuis les sources",
      "docs.bnP": "Exécutez les 138 tests Swift Testing (18 suites) sur macOS ou vérifiez la compilation Simulateur iOS sous Xcode 27.3 :",

      /* Privacy Page */
      "pol.kicker": "Confidentialité & Sécurité",
      "pol.title": "Politique de confidentialité locale",
      "pol.subtitle": "Local MLX ne collecte aucune analytique, n’intègre aucun SDK publicitaire ou de suivi, et conserve modèles, documents, OCR et secrets strictement sur vos appareils Apple.",
      "pol.tocAria": "Sections de confidentialité",
      "pol.tocLocal": "1. Exécution sur l’appareil",
      "pol.tocCloud": "2. Synchro iCloud Drive optionnelle",
      "pol.tocNet": "3. Connexions réseau",
      "pol.tocSec": "4. Contrôles Skills, MCP & API",
      "pol.tocManifest": "5. Manifestes Apple PrivacyInfo",
      "pol.locH": "1. Exécution locale et collecte de données",
      "pol.locP": "Local MLX exécute les modèles de langage et vision-langage sur votre CPU, GPU et Neural Engine Apple Silicon via mlx-swift-lm. Prompts, échanges, images, PDF, dictée audio et vecteurs ne sont jamais transmis au développeur ni à un cloud d’inférence tiers.",
      "pol.locL1": "Zéro télémétrie ni traceur : aucune analytique comportementale, aucun identifiant publicitaire ni serveur de journalisation distant n’existe dans le code.",
      "pol.locL2": "Intégrité du stockage local : les fichiers endommagés sont isolés dans un dossier Quarantine local sans suppression destructive.",
      "pol.locL3": "Voix et OCR locaux : la dictée vocale (OnDeviceSpeechInput) impose le mode hors ligne sans repli réseau et Vision OCR traite les images localement.",
      "pol.cldH": "2. Synchronisation iCloud Drive optionnelle (iCloud.com.theonoel.LocalMLX)",
      "pol.cldP": "La synchronisation entre vos appareils utilise votre conteneur iCloud Drive privé uniquement lorsque vous l’activez dans Réglages > Synchronisation iCloud.",
      "pol.netH": "3. Activité réseau sortante explicite",
      "pol.netP": "Hors iCloud Drive privé, Local MLX n’établit de connexion réseau que sur action explicite de votre part :",
      "pol.netL1": "Catalogue & téléchargements Hugging Face : consultation des métadonnées et téléchargement des fichiers safetensors vers le cache local.",
      "pol.netL2": "Import Skill GitHub : récupération d’un fichier Markdown brut jusqu’à 512 Ko avec redirections HTTP bloquées.",
      "pol.netL3": "Passerelles MCP & API locale : strictement bornées aux adresses locales loopback (127.0.0.1, localhost, [::1]).",
      "pol.netL4": "Recherche web (désactivée tant que vous ne l’activez pas) : les mots recherchés vont à DuckDuckGo ou Wikipédia, ou au serveur SearXNG, au compte Brave Search ou Tavily que vous configurez, et l’appareil télécharge les pages lues.",
      "pol.secH": "4. Sécurité des Skills, MCP et bacs à sable",
      "pol.secL1": "Centre Skills : analyse uniquement le Markdown, rejette les liens symboliques ZIP et écarte tout script exécutable.",
      "pol.secL2": "Intégrations MCP : les 8 préréglages démarrent désactivés ; macOS limite stdio à npx/uvx ; chaque appel exige votre validation explicite.",
      "pol.secL3": "Bacs à sable App & Widget : l’app et WidgetKit partagent l’App Group group.com.theonoel.LocalMLX uniquement pour la lecture télémétrique widget et les raccourcis.",
      "pol.manH": "5. Manifestes PrivacyInfo vérifiés",
      "pol.manP": "Les deux cibles (Local MLX et LocalMLXWidgets) déclarent NSPrivacyTracking = false, aucun domaine de suivi, aucune donnée collectée, et les API à motif requis (File Timestamp, User Defaults, Disk Space, System Boot Time), avec ITSAppUsesNonExemptEncryption = NO.",
      "pol.contact": "Toute question ou signalement de vulnérabilité peut être déposé via GitHub Security Advisories sur"
    }
  };

  const TOUR_SLOTS = [
    {
      id: "chat",
      img: "assets/preview-unloaded-conversation.png",
      en: {
        title: "Model-Independent Chat & Lazy Lifecycle",
        desc: "Browse saved transcripts, branches, and projects instantaneously without allocating Metal GPU memory until you send or regenerate a prompt.",
        alt: "Local MLX chat interface showing unloaded conversation history and inline model recovery banner",
        points: [
          "Reads conversations even when the original model is unloaded or absent on this Mac/iPhone.",
          "Explicit recovery banner surfaces one-click Find in Model Center actions without blocking history.",
          "Includes branch switcher, attachments, 16 slash commands, and offline speech playback."
        ]
      },
      fr: {
        title: "Chat indépendant du modèle & cycle paresseux",
        desc: "Consultez vos échanges, branches et projets instantanément sans allouer la mémoire GPU Metal tant qu’aucune génération n’est lancée.",
        alt: "Interface de discussion Local MLX affichant un historique lisible sans modèle chargé et une bannière d’état claire",
        points: [
          "Ouvre vos conversations même si le modèle d’origine n’est pas installé sur cet appareil.",
          "Bannière non bloquante avec action directe vers le Model Center sans masquer la discussion.",
          "Branchement des réponses, pièces jointes, 16 commandes slash et lecture vocale hors ligne."
        ]
      }
    },
    {
      id: "telemetry",
      img: "assets/preview-telemetry.png",
      en: {
        title: "Swift Charts Telemetry & 5-Profile Benchmarks",
        desc: "Track real-time token throughput, TTFT latency, prefill speed, thermal state, and Unified Memory allocations directly against your Apple Silicon chip.",
        alt: "Performance & Telemetry sheet showing Apple M5 Pro hardware stats, decode chart, memory bars, and benchmark history",
        points: [
          "Displays Chip, Unified Memory, Bandwidth, Metal Working Set, Active Profile, and Debug/Release tag.",
          "Breaks down active footprint across Weights, KV / Cache, and Free headroom.",
          "Runs deterministic benchmarks and exports JSON / CSV reports comparing Decode, Prefill, and TTFT."
        ]
      },
      fr: {
        title: "Télémétrie Swift Charts & Suite 5 profils",
        desc: "Suivez le débit temps réel en jetons/s, la latence TTFT, le pré-remplissage, l’état thermique et la répartition mémoire unifiée sur votre puce Apple Silicon.",
        alt: "Panneau Performances et Télémétrie sur Apple M5 Pro avec courbe en direct, jauge mémoire et historique des benchmarks",
        points: [
          "Affiche puce, mémoire unifiée, bande passante, plafond Metal, profil actif et mode Debug/Release.",
          "Distingue poids du modèle, cache KV et marge mémoire libre en un coup d’œil.",
          "Exécute des benchmarks déterministes comparant décodage, pré-remplissage et TTFT avec export JSON / CSV."
        ]
      }
    },
    {
      id: "catalog",
      img: "assets/preview-model-catalog.png",
      en: {
        title: "Hugging Face Catalog With Honest Estimates",
        desc: "Filter quantized MLX repositories by architecture, parameter scale, license, modality, and estimated RAM compatibility before downloading.",
        alt: "Model Catalog card displaying quantization badge, RAM estimate, likely fits indicator, and safetensors download",
        points: [
          "Highlights file footprint vs. estimated Unified Memory requirement (e.g. Likely fits).",
          "Pre-checks config.json, tokenizer, and weights without making false loadability guarantees.",
          "Direct deep link to repository card and instant cancel/retry controls."
        ]
      },
      fr: {
        title: "Catalogue Hugging Face & estimations transparentes",
        desc: "Filtrez les dépôts MLX par architecture, quantification, licence, modalité et adéquation mémoire avant le téléchargement.",
        alt: "Carte catalogue affichant quantification, estimation RAM, badge de compatibilité estimée et transfert safetensors",
        points: [
          "Compare la taille sur disque et l’empreinte RAM estimée sur votre machine.",
          "Vérifie config.json, tokenizer et poids sans promettre à tort le chargement avant exécution MLX.",
          "Lien direct vers la fiche Hugging Face et contrôles annulation / reprise."
        ]
      }
    },
    {
      id: "downloads",
      img: "assets/preview-download-progress.png",
      en: {
        title: "Byte-Weighted Sub-1% Download Progress",
        desc: "Eliminate stuck 0% bars on multi-gigabyte models with continuous fractional byte progress, EMA throughput smoothing, and stage visibility.",
        alt: "Download Progress Stages showing fractional 0.3% initial transfer and multi-shard safetensors download speed",
        points: [
          "Shows fractional precision below 1% (0.3% · 15.9 MB / 4.62 GB) on first bytes received.",
          "Reports real transfer rate (48.2 MB/s) and ETA after sufficient sliding-window samples.",
          "Safely reuses cached shards inside HubCache after cancellations or retries."
        ]
      },
      fr: {
        title: "Progression pondérée sous 1 % & reprise fiable",
        desc: "Fini les barres figées à 0 % sur les modèles multi-gigaoctets : suivi décimal par octet, débit lissé et étapes explicites.",
        alt: "Étapes de téléchargement montrant 0,3 % au démarrage puis 42 % avec vitesse lissée et temps restant",
        points: [
          "Précision fractionnaire dès les premiers mégaoctets reçus (0,3 % · 15,9 Mo / 4,62 Go).",
          "Calcul lissé de vitesse (48,2 Mo/s) et d’estimation temporelle sur fenêtre glissante.",
          "Réutilisation sûre des fragments HubCache après annulation ou relance."
        ]
      }
    },
    {
      id: "skills",
      img: "assets/preview-skills-center.png",
      en: {
        title: "Native Skills Center — Markdown Only, Zero Scripts",
        desc: "Inspect 10 built-in skills or import folders, ZIPs, and GitHub Markdown files with visible token budgets and script isolation.",
        alt: "Skills Center listing built-in skills, category filter chips, context budget metadata, and Markdown prompt body",
        points: [
          "Shows exact token and character footprint against the 12,000-character system budget.",
          "Pre-scans ZIP archives for symlinks, entry caps (60), and size limits (5 MiB).",
          "Automatically strips and flags executable scripts before preview or save."
        ]
      },
      fr: {
        title: "Centre Skills — Markdown uniquement, zéro script",
        desc: "Parcourez les 10 Skills intégrés ou importez dossiers, archives ZIP et fichiers GitHub avec budget de jetons visible.",
        alt: "Centre Skills présentant les compétences intégrées, filtres de catégorie, budget estimé et instructions Markdown",
        points: [
          "Indique le poids exact en jetons et caractères face au plafond de 12 000 caractères.",
          "Pré-analyse les archives ZIP (liens symboliques refusés, 60 entrées max, 5 Mio max).",
          "Isole et exclut tout script exécutable avant prévisualisation et enregistrement."
        ]
      }
    }
  ];

  const PROFILES = {
    automatic: {
      slash: "/profile auto",
      kv: { en: "Opt-in KV quantization", fr: "Quantification KV optionnelle" },
      en: {
        title: "Automatic",
        summary: "Adapts GPU memory, prefill batching, and cache limits dynamically to your Apple Silicon RAM, thermal state, and Low Power Mode.",
        badge: "M-series & A-series",
        thermal: "Auto-downgrades on Serious/Critical",
        memory: "Dynamic per physical RAM",
        workload: "Adaptive daily Mac & iOS sessions"
      },
      fr: {
        title: "Automatique",
        summary: "Adapte la mémoire GPU, les lots de pré-remplissage et le cache selon la RAM Apple Silicon, la chauffe et le mode économie d’énergie.",
        badge: "Puces série M & série A",
        thermal: "Rétrogradation si Élevé/Critique",
        memory: "Dynamique selon la RAM physique",
        workload: "Sessions quotidiennes adaptatives Mac & iOS"
      }
    },
    energyEfficient: {
      slash: "/profile energy",
      kv: { en: "Lower heat & power", fr: "Chauffe & énergie réduites" },
      en: {
        title: "Energy Efficient",
        summary: "Minimizes power draw, thermal buildup, and GPU cache pressure for quiet unplugged sessions on MacBook, iPad, or iPhone.",
        badge: "Battery-first tuning",
        thermal: "Proactive low thermal envelope",
        memory: "Conservative GPU cache fraction",
        workload: "Unplugged travel & quiet writing"
      },
      fr: {
        title: "Économe en énergie",
        summary: "Réduit la consommation, la chauffe et la pression mémoire GPU pour des sessions silencieuses sur batterie.",
        badge: "Priorité autonomie",
        thermal: "Enveloppe thermique basse continue",
        memory: "Fraction de cache GPU conservatrice",
        workload: "Mobilité sur batterie & rédaction calme"
      }
    },
    balanced: {
      slash: "/profile balanced",
      kv: { en: "Safe unified headroom", fr: "Marge mémoire sûre" },
      en: {
        title: "Balanced",
        summary: "Delivers responsive interactive speed alongside comfortable Unified Memory headroom for Xcode, browsers, and Document Workspaces.",
        badge: "Default 8–16 GB sweet spot",
        thermal: "Steady sustained throughput",
        memory: "Balanced Metal working set",
        workload: "Coding, RAG workspaces & multi-tasking"
      },
      fr: {
        title: "Équilibré",
        summary: "Offre un débit réactif tout en préservant une marge mémoire confortable pour Xcode, le navigateur et vos documents.",
        badge: "Idéal 8–16 Go unifiés",
        thermal: "Débit soutenu régulier",
        memory: "Allocation Metal équilibrée",
        workload: "Développement, RAG et multitâche"
      }
    },
    maxPerformance: {
      slash: "/profile max",
      kv: { en: "Wired Metal priority", fr: "Mémoire Metal maximale" },
      en: {
        title: "Maximum Performance",
        summary: "Maximizes wired Metal GPU allocations (`WiredMemoryTicket`) and prefill throughput on 24 GB+ Apple Silicon Macs.",
        badge: "Recommended >= 22 GB RAM",
        thermal: "Peak active cooling budget",
        memory: "Full safe wired Metal ceiling",
        workload: "Large 8B+ models & Release benchmarks"
      },
      fr: {
        title: "Performances maximales",
        summary: "Maximise l’allocation GPU câblée (WiredMemoryTicket) et le débit de pré-remplissage sur Mac Apple Silicon 24 Go et plus.",
        badge: "Recommandé >= 22 Go RAM",
        thermal: "Plafond actif haute performance",
        memory: "Plafond Metal câblé maximal sûr",
        workload: "Grands modèles 8B+ & benchmarks Release"
      }
    },
    lowMemory: {
      slash: "/profile low",
      kv: { en: "Compact context caps", fr: "Fenêtre contexte bornée" },
      en: {
        title: "Low Memory",
        summary: "Tightens KV cache caps and GPU working set ceilings so smaller devices stay smooth without jetsam terminations.",
        badge: "iPhone & baseline devices",
        thermal: "Aggressive memory protection",
        memory: "Minimal GPU cache reservation",
        workload: "iOS devices & heavy background load"
      },
      fr: {
        title: "Mémoire réduite",
        summary: "Resserre les plafonds KV et le cache Metal afin d’éviter toute pression mémoire critique sur iPhone et configurations modestes.",
        badge: "iPhone & appareils compacts",
        thermal: "Protection mémoire stricte",
        memory: "Réservation cache minimale",
        workload: "Sessions iPhone & charge multitâche"
      }
    }
  };

  let currentLang = "en";
  let currentTheme = "light";
  let currentTourId = "chat";
  let currentProfileId = "automatic";
  let lightboxIndex = 0;
  let lastFocusedBeforeModal = null;

  function detectInitialLang() {
    try {
      const saved = localStorage.getItem(STORAGE_LANG);
      if (saved === "en" || saved === "fr") return saved;
    } catch (_) {}
    return navigator.language && navigator.language.toLowerCase().startsWith("fr") ? "fr" : "en";
  }

  function detectInitialTheme() {
    try {
      const saved = localStorage.getItem(STORAGE_THEME);
      if (saved === "light" || saved === "dark") return saved;
    } catch (_) {}
    return window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light";
  }

  function applyTheme(theme) {
    currentTheme = theme === "dark" ? "dark" : "light";
    document.documentElement.setAttribute("data-theme", currentTheme);
    const sun = document.getElementById("theme-icon-sun");
    const moon = document.getElementById("theme-icon-moon");
    if (sun && moon) {
      sun.hidden = currentTheme === "dark";
      moon.hidden = currentTheme !== "dark";
    }
    try {
      localStorage.setItem(STORAGE_THEME, currentTheme);
    } catch (_) {}
  }

  function applyLang(lang) {
    currentLang = lang === "fr" ? "fr" : "en";
    document.documentElement.lang = currentLang;
    const dict = I18N[currentLang];
    const page = document.body.getAttribute("data-page") || "home";
    const metaInfo = dict._meta && dict._meta[page];
    if (metaInfo) {
      document.title = metaInfo.title;
      const metaDesc = document.querySelector('meta[name="description"]');
      if (metaDesc) metaDesc.setAttribute("content", metaInfo.desc);
    }

    document.querySelectorAll("[data-i18n]").forEach((el) => {
      const key = el.getAttribute("data-i18n");
      if (key && Object.prototype.hasOwnProperty.call(dict, key)) {
        el.textContent = dict[key];
      }
    });

    document.querySelectorAll("[data-i18n-aria]").forEach((el) => {
      const key = el.getAttribute("data-i18n-aria");
      if (key && Object.prototype.hasOwnProperty.call(dict, key)) {
        el.setAttribute("aria-label", dict[key]);
      }
    });

    document.querySelectorAll("[data-i18n-alt]").forEach((el) => {
      const key = el.getAttribute("data-i18n-alt");
      if (key && Object.prototype.hasOwnProperty.call(dict, key)) {
        el.setAttribute("alt", dict[key]);
      }
    });

    document.querySelectorAll(".lang-btn").forEach((btn) => {
      btn.setAttribute("aria-pressed", btn.getAttribute("data-lang") === currentLang ? "true" : "false");
    });

    renderTour();
    renderProfile();
    renderLightbox();

    try {
      localStorage.setItem(STORAGE_LANG, currentLang);
    } catch (_) {}
  }

  function renderTour() {
    const img = document.getElementById("tour-image");
    const heading = document.getElementById("tour-heading");
    const desc = document.getElementById("tour-desc");
    const points = document.getElementById("tour-points");
    const zoomBtn = document.getElementById("tour-zoom-btn");
    if (!img || !heading || !desc || !points) return;

    const slot = TOUR_SLOTS.find((s) => s.id === currentTourId) || TOUR_SLOTS[0];
    const copy = slot[currentLang];
    img.src = slot.img;
    img.alt = copy.alt;
    heading.textContent = copy.title;
    desc.textContent = copy.desc;
    if (zoomBtn) zoomBtn.setAttribute("data-shot", slot.id);

    points.innerHTML = "";
    copy.points.forEach((line) => {
      const li = document.createElement("li");
      li.innerHTML = `<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="20 6 9 17 4 12"></polyline></svg>`;
      const span = document.createElement("span");
      span.textContent = line;
      li.appendChild(span);
      points.appendChild(li);
    });

    document.querySelectorAll("[data-tour-tab]").forEach((tab) => {
      const selected = tab.getAttribute("data-tour-tab") === slot.id;
      tab.setAttribute("aria-selected", selected ? "true" : "false");
    });
  }

  function renderProfile() {
    const titleEl = document.getElementById("profile-title");
    const sumEl = document.getElementById("profile-summary-text");
    const hwBadge = document.getElementById("profile-hardware-badge");
    const kvBadge = document.getElementById("profile-kv-badge");
    const thermalEl = document.getElementById("profile-thermal");
    const memEl = document.getElementById("profile-memory");
    const slashEl = document.getElementById("profile-slash");
    const workEl = document.getElementById("profile-workload");
    if (!titleEl || !sumEl) return;

    const data = PROFILES[currentProfileId] || PROFILES.automatic;
    const copy = data[currentLang];
    titleEl.textContent = copy.title;
    sumEl.textContent = copy.summary;
    if (hwBadge) hwBadge.textContent = copy.badge;
    if (kvBadge) kvBadge.textContent = data.kv[currentLang];
    if (thermalEl) thermalEl.textContent = copy.thermal;
    if (memEl) memEl.textContent = copy.memory;
    if (slashEl) slashEl.textContent = data.slash;
    if (workEl) workEl.textContent = copy.workload;

    document.querySelectorAll("[data-profile]").forEach((btn) => {
      const selected = btn.getAttribute("data-profile") === currentProfileId;
      btn.setAttribute("aria-selected", selected ? "true" : "false");
    });
  }

  function renderLightbox() {
    const box = document.getElementById("lightbox");
    if (!box || box.hidden) return;
    const slot = TOUR_SLOTS[lightboxIndex] || TOUR_SLOTS[0];
    const copy = slot[currentLang];
    const title = document.getElementById("lightbox-title");
    const counter = document.getElementById("lightbox-counter");
    const img = document.getElementById("lightbox-img");
    const caption = document.getElementById("lightbox-caption");

    if (title) title.textContent = copy.title;
    if (counter) counter.textContent = `${lightboxIndex + 1} / ${TOUR_SLOTS.length}`;
    if (img) {
      img.src = slot.img;
      img.alt = copy.alt;
    }
    if (caption) caption.textContent = copy.desc;
  }

  function openLightbox(shotId, opener) {
    const box = document.getElementById("lightbox");
    if (!box) return;
    const idx = TOUR_SLOTS.findIndex((s) => s.id === shotId);
    lightboxIndex = idx >= 0 ? idx : 0;
    lastFocusedBeforeModal = opener || document.activeElement;
    box.hidden = false;
    document.body.style.overflow = "hidden";
    renderLightbox();
    const closeBtn = document.getElementById("lightbox-close");
    if (closeBtn) closeBtn.focus();
  }

  function closeLightbox() {
    const box = document.getElementById("lightbox");
    if (!box || box.hidden) return;
    box.hidden = true;
    document.body.style.overflow = "";
    if (lastFocusedBeforeModal && typeof lastFocusedBeforeModal.focus === "function") {
      lastFocusedBeforeModal.focus();
    }
    lastFocusedBeforeModal = null;
  }

  function setDrawerOpen(isOpen) {
    const drawer = document.getElementById("mobile-drawer");
    const menuBtn = document.getElementById("mobile-menu-toggle");
    if (!drawer || !menuBtn) return;
    drawer.setAttribute("data-open", isOpen ? "true" : "false");
    drawer.setAttribute("aria-hidden", isOpen ? "false" : "true");
    menuBtn.setAttribute("aria-expanded", isOpen ? "true" : "false");
    const dict = I18N[currentLang];
    menuBtn.setAttribute("aria-label", isOpen ? dict["common.menuClose"] : dict["common.menuOpen"]);
  }

  document.addEventListener("DOMContentLoaded", () => {
    applyTheme(detectInitialTheme());
    applyLang(detectInitialLang());

    const themeBtn = document.getElementById("theme-toggle");
    if (themeBtn) {
      themeBtn.addEventListener("click", () => {
        applyTheme(currentTheme === "dark" ? "light" : "dark");
      });
    }

    document.querySelectorAll(".lang-btn").forEach((btn) => {
      btn.addEventListener("click", () => {
        applyLang(btn.getAttribute("data-lang"));
      });
    });

    const menuBtn = document.getElementById("mobile-menu-toggle");
    if (menuBtn) {
      menuBtn.addEventListener("click", () => {
        const isOpen = document.getElementById("mobile-drawer")?.getAttribute("data-open") === "true";
        setDrawerOpen(!isOpen);
      });
    }

    document.querySelectorAll(".mobile-drawer-nav a").forEach((link) => {
      link.addEventListener("click", () => setDrawerOpen(false));
    });

    document.querySelectorAll("[data-tour-tab]").forEach((tab) => {
      tab.addEventListener("click", () => {
        currentTourId = tab.getAttribute("data-tour-tab") || "chat";
        renderTour();
      });
    });

    document.querySelectorAll("[data-profile]").forEach((btn) => {
      btn.addEventListener("click", () => {
        currentProfileId = btn.getAttribute("data-profile") || "automatic";
        renderProfile();
      });
    });

    const heroZoom = document.getElementById("hero-zoom-btn");
    if (heroZoom) heroZoom.addEventListener("click", () => openLightbox("chat", heroZoom));

    const tourZoom = document.getElementById("tour-zoom-btn");
    if (tourZoom) tourZoom.addEventListener("click", () => openLightbox(currentTourId, tourZoom));

    const tourExpand = document.getElementById("tour-expand-btn");
    if (tourExpand) tourExpand.addEventListener("click", () => openLightbox(currentTourId, tourExpand));

    const lbPrev = document.getElementById("lightbox-prev");
    const lbNext = document.getElementById("lightbox-next");
    const lbClose = document.getElementById("lightbox-close");
    const lbBox = document.getElementById("lightbox");

    if (lbPrev) {
      lbPrev.addEventListener("click", () => {
        lightboxIndex = (lightboxIndex - 1 + TOUR_SLOTS.length) % TOUR_SLOTS.length;
        renderLightbox();
      });
    }
    if (lbNext) {
      lbNext.addEventListener("click", () => {
        lightboxIndex = (lightboxIndex + 1) % TOUR_SLOTS.length;
        renderLightbox();
      });
    }
    if (lbClose) lbClose.addEventListener("click", closeLightbox);
    if (lbBox) {
      lbBox.addEventListener("click", (ev) => {
        if (ev.target === lbBox) closeLightbox();
      });
    }

    document.addEventListener("keydown", (ev) => {
      if (ev.key === "Escape") {
        closeLightbox();
        setDrawerOpen(false);
      } else if (lbBox && !lbBox.hidden) {
        if (ev.key === "ArrowLeft") {
          lightboxIndex = (lightboxIndex - 1 + TOUR_SLOTS.length) % TOUR_SLOTS.length;
          renderLightbox();
        } else if (ev.key === "ArrowRight") {
          lightboxIndex = (lightboxIndex + 1) % TOUR_SLOTS.length;
          renderLightbox();
        }
      }
    });
  });
})();
