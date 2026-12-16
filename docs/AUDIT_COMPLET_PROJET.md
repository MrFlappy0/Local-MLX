# Audit complet du projet — Local MLX

Date : 16 décembre 2026
Périmètre : dépôt complet, architecture applicative, services, persistance, interface, sécurité, tests, CI et documentation

## Synthèse exécutive

Local MLX est une application native ambitieuse et globalement bien structurée. Elle couvre le chat local MLX, les modèles texte et vision, l’historique, les pièces jointes, la recherche documentaire, les modèles MCP, l’API loopback, l’iCloud Drive opt-in, les widgets et les plateformes macOS/iOS/iPadOS. Les protections principales autour des données locales, des téléchargements, des conversations et des intégrations externes sont déjà présentes.

Le projet constitue une base solide, mais sa principale dette technique est la taille des composants centraux : `LocalChatViewModel` représente plus de 1 700 lignes, `LocalChatEngine` plus de 1 500, `LocalConversationStore` plus de 870, et plusieurs écrans ou services dépassent 700 lignes. Cette concentration augmente le coût des changements, les risques de régression et la difficulté à tester isolément les comportements.

Le projet comporte environ 34 257 lignes de Swift réparties sur 103 fichiers Swift, dont le code d’application, les extensions, les widgets et les tests. Les tests existants sont nombreux et couvrent surtout les politiques déterministes, la persistance, le catalogue, MCP, les documents et les paramètres. Ils ne remplacent toutefois pas encore une matrice de tests UI, de reprise après interruption, de mémoire sous pression ou de validation sur appareils physiques.

### État global

| Domaine | État | Priorité |
|---|---|---|
| Architecture | Bonne séparation générale, acteurs pour les opérations sensibles | P2 |
| MLX et génération | Concurrence sérialisée et arrêt/reset robustes | P1 |
| Confidentialité | Traitement local, opt-in réseau, boucles locales | P1 |
| Persistance | Atomicité, quarantaine, sauvegarde et reprise transactionnelle | P2 |
| iCloud | Fusion non destructive, mais politique LWW globale | P1 |
| Interface SwiftUI | Native, adaptative macOS/iOS, écrans nombreux | P2 |
| Tests | Suite complète macOS exécutée ; validations sur appareils physiques et UI encore ouvertes | P1 |
| CI | Vérifie macOS, iOS Simulator et le site, mais pas assez de portes | P1 |

## 1. Inventaire du dépôt

### 1.1 Fonctionnalités principales

- Chat local avec chargement à la demande des modèles MLX.
- Historique de conversations lisible sans modèle chargé.
- Modèles texte et vision avec profils de performance.
- Téléchargements pondérés par octets depuis Hugging Face.
- Bibliothèque de modèles locale et assistant de choix.
- Espace documentaire avec PDF, images, texte, Markdown et CSV.
- Recherche locale BM25, avec reclassement et rappel sémantiques sur l’appareil lorsque les embeddings NaturalLanguage sont disponibles.
- Centre Skills avec import de fichiers, dossiers, archives et URLs approuvées.
- Intégrations MCP stdio et HTTP loopback.
- API HTTP locale compatible OpenAI.
- Dictée sur appareil et lecture vocale système.
- Widgets, Live Activity, App Intents et menu bar macOS.
- Synchronisation iCloud Drive opt-in des conversations et préférences non sensibles.
- Sauvegardes JSON versionnées et exports Markdown.

### 1.2 Organisation observée

| Zone | Rôle |
|---|---|
| `Local MLX/Models` | Types de domaine, conversation, paramètres, skills, documents |
| `Local MLX/Services` | MLX, bibliothèques, persistance, API, MCP, iCloud, extraction |
| `Local MLX/Views` | SwiftUI chat, historique, modèles, documents, settings |
| `Local MLX/Platforms` | Racines de navigation macOS/iOS |
| `Local MLXTests` | Tests Swift Testing |
| `LocalMLXShared` | Types communs widgets, Live Activity, intents |
| `LocalMLXWidgets` | Extension WidgetKit |
| `website` | Site statique de présentation |
| `.github/workflows/ci.yml` | Vérifications CI |
| `docs` | Benchmarks, skills et documentation technique |

## 2. Architecture

### 2.1 Points forts

- `LocalChatEngine` est un `actor`, ce qui conserve un accès exclusif à `ChatSession` et sérialise chargement, génération, benchmark et reset (`LocalChatEngine.swift:242`).
- Le reset annule la génération puis attend sa fin avant de remplacer la session (`LocalChatEngine.swift:521-536`).
- Le modèle de présentation repose sur `@MainActor` et `@Observable`, avec des objets d’état séparés des acteurs.
- Les services d’écriture persistante sont majoritairement des acteurs ou des types purs testables.
- `AppCoordinator` centralise correctement la liaison entre bibliothèque, conversation, chat, API, parole et iCloud.
- `LocalConversationStore` utilise des fichiers JSON individuels avec écriture atomique, index et quarantaine (`LocalConversationStore.swift:154-195`, `254-278`, `846-859`).
- Les imports de sauvegarde passent par un staging opérationnel et un journal de reprise (`LocalConversationStore.swift:449-471`, `563-640`).

### 2.2 Risques d’architecture

#### P1 — Découper les composants centraux

Les fichiers suivants concentrent trop de responsabilités :

- `LocalChatViewModel.swift` : 1 773 lignes
- `LocalChatEngine.swift` : 1 532 lignes
- `ChatView.swift` : 1 351 lignes
- `LocalMCPClientService.swift` : 1 021 lignes
- `SkillsCenterView.swift` : 941 lignes
- `LocalConversationStore.swift` : 875 lignes
- `LocalDocumentWorkspaceStore.swift` : 788 lignes
- `LocalAPIServer.swift` : 750 lignes

Ces dimensions rendent difficile de vérifier qu’une modification ne perturbe pas une autre fonctionnalité. Elles augmentent aussi le temps de compilation incrémentale et le risque de `@MainActor`/acteur surchargé.

#### P2 — Créer des frontières nommées

Proposer des composants intermédiaires adaptés au métier :

- `ChatGenerationController` : chargement, génération, arrêt, relance.
- `ChatConversationSessionController` : ouverture, reset, branchement et sauvegarde.
- `ChatStreamingStateReducer` : coalescing des chunks, métriques et premiers jetons.
- `ModelLifecycleService` : chargement, déchargement, mémoire et auto-unload.
- `ConversationBackupService` : export, staging, import et reprise.
- `DocumentIndexService` : extraction, BM25, métadonnées et sources.
- `MCPTransportClient` : stdio séparé du transport HTTP.

Cette découpe ne doit pas transformer l’application en architecture générique. Ajouter seulement des unités ayant une responsabilité claire et testable.

#### P2 — Réduire les dépendances globales

Plusieurs stores utilisent des singletons, `UserDefaults` ou des chemins du système directement. Le code reste testable grâce à des injections partielles, mais certaines suites doivent isoler les lectures globales. Une composition racine plus explicite rendrait les previews, les tests et les processus d’import plus prévisibles.

## 3. MLX, génération et mémoire

### Points positifs

- Toutes les opérations de session sont gardées dans l’actor MLX.
- La documentation distingue correctement le chargement et la lecture de conversation.
- Les métriques séparées TTFT, visible TTFT, débit préfill et débit génération évitent les valeurs synthétiques.
- Le système possède un cadre de profil matériel et de mémoire Metal.
- Les stop sequences, le streaming externe et l’annulation sont traités dans des structures dédiées.
- Le profil de performance adaptatif est maintenant le défaut ; les estimations de taille, de RAM et de contexte réservent davantage de mémoire sur iOS que sur macOS.

### P1 — Formaliser une machine d’état unique

Plusieurs booléens décrivent aujourd’hui l’activité : `isLoadingModel`, `isGenerating`, `isBenchmarking`, `isUnloadingModel`, `isResettingConversation`, `activeExternalRequestCount`. Une énumération interne unique comme `ChatOperationState` réduirait les états invalides et simplifierait les commandes UI.

Tests à ajouter :

- tentative de chargement pendant génération ;
- unload pendant chargement ;
- reset pendant génération ;
- réponse API pendant changement de conversation ;
- mémoire warning pendant génération ;
- annulation suivie immédiatement d’une nouvelle génération ;
- rotation entre deux modèles sans fuite de session.

### P1 — Tester les politiques mémoire sur appareils physiques

Les profils sont pertinents, mais les seuils doivent être validés sur M1/M2/M3/M4/M5, iPhone et iPad. Ajouter des tests/rapports avec :

- mémoire recommandée ;
- mémoire active/cache ;
- thermal state ;
- low power mode ;
- max working set ;
- charge exacte avant/après unload ;
- comportement après mémoire warning ;
- interruption en arrière-plan.

## 4. Persistance et intégrité des données

### Points positifs

- Écriture atomique des conversations et de l’index.
- Détection des liens symboliques et des fichiers irréguliers.
- Quarantaine des fichiers corrompus.
- Limites explicites pour les sauvegardes : 256 Mio, 10 000 conversations, 250 000 messages.
- Journal de reprise pour les imports.
- Fusion iCloud fondée sur les identifiants UUID.
- Les documents sources ne sont pas copiés et les chemins sont conservés comme données locales.

### P1 — Durcir la synchronisation iCloud

La synchronisation utilise une stratégie last-write-wins sur l’intégralité d’une conversation (`iCloudConversationSyncService.swift:9-52`). Les horloges locales peuvent être légèrement divergentes et un conflit peut écraser une branche ou les messages les plus récents.

Améliorations recommandées :

- ajouter une version de document ou un vector clock ;
- dédupliquer les horodatages en cas d’égalité ;
- gérer séparément les métadonnées, branches, messages et tombstones ;
- enregistrer une copie locale du conflit plutôt que de l’écraser silencieusement ;
- afficher une date de conflit et une action de résolution ;
- rendre la suppression tombstone plus visible dans l’interface.

Les tombstones peuvent aussi évoluer indéfiniment. Ajouter une politique de nettoyage basée sur l’âge ou sur l’absence des conversations locales/distantes.

### P1 — Étendre les tests de reprise

Les tests actuels couvrent le stockage et les imports, mais ajouter explicitement :

- coupure pendant l’écriture du journal ;
- coupure après copie de staging avant le commit ;
- coupure après commit avant suppression du journal ;
- index absent ou corrompu ;
- conversation valide avec index inconnu ;
- collision d’identifiants incompatible ;
- migration de schéma ;
- changement de dossier d’historique vers et depuis macOS ;
- disque plein ;
- permissions refusées ;
- fichier remplacé par un lien symbolique.

## 5. API locale

### Points positifs

- Liaison stricte sur IPv4 loopback (`127.0.0.1`) et port valide.
- Jeton temporaire par défaut.
- Option de jeton persistant stockée dans le Keychain.
- Comparaison du bearer token en temps constant.
- Type JSON et limite de 1 Mio sur le body.
- Timeout de lecture de 15 secondes.
- Maximum de huit connexions configuré.
- Réponse SSE avec traitement des erreurs.

Références : `LocalAPIServer.swift:40-42`, `214-253`, `527-560`, `622-625`.

### P1 — Ajouter une protection contre les abus

Même sur loopback, un autre processus local peut appeler l’API. Durcir avec :

- limite de taux par IP/connexion ;
- maximum de sessions externes simultanées ;
- timeout global de génération, non seulement timeout de lecture ;
- invalidation du jeton statique en cas de découverte de fuite ;
- audit local minimal des appels actifs ;
- bannière persistante lorsque l’API est active ;
- arrêt automatique à la fermeture ou la déconnexion.

### P2 — Clarifier la compatibilité API

Documenter et tester séparément :

- OpenAI chat completions ;
- stream/non-stream ;
- stop sequences ;
- `max_tokens` ;
- messages système ;
- contenus multimodaux ;
- outils ;
- modèles chargés ;
- erreurs HTTP et SSE ;
- compatibilité clients tiers.

## 6. MCP et outils externes

### Points forts

- MCP HTTP limité à `127.0.0.1`, `localhost` ou `::1` (`LocalMCPClientService.swift:384-386`).
- Redirections HTTP bloquées (`LocalMCPClientService.swift:425-438`).
- Timeout request/resource court.
- Réponse HTTP limitée à 2 Mio.
- Presets désactivés par défaut.
- Approbation explicite pour les outils à effet secondaire.
- Sorties MCP traitées comme données non fiables.

### P1 — Réduire le risque des processus stdio

Les presets stdio lancent `npx` ou `uvx` avec des arguments utilisateur/configurables. Ajouter une couche de lancement plus stricte :

- liste blanche des exécutables autorisés ;
- validation complète du chemin ;
- expiration du token/processus ;
- isolation du dossier de travail ;
- journalisation locale des commandes sans arguments secrets ;
- quota CPU/mémoire/disque ;
- arrêt garanti à la sortie de l’app ;
- contenu stdout/stderr borné ;
- test des méthodes non approuvées.

### P1 — Audit de confirmation

Les confirmations MCP doivent être liées à une preuve claire : nom de serveur, nom d’outil, arguments censurés, conséquence attendue. Vérifier que les écritures, suppressions, commandes shell et modifications SQLite nécessitent une confirmation, même si leur nom semble inoffensif.

## 7. Interface SwiftUI

### Points forts

- Navigation native avec `NavigationSplitView` sur macOS/iPad et `TabView` compacte sur iPhone.
- Utilisation de vues sémantiques, boutons, formulaires, toolbars et feuilles.
- Support du premier lancement et des états vide/chargement.
- Catégories Settings structurées.
- Localisation anglaise/française avec catalogue `Localizable.xcstrings`.
- Aucune occurrence observable de `fatalError`, `preconditionFailure`, `try!` ou `as!` dans le code Swift audité.

### P1 — Tests UI sur les états critiques

Ajouter des tests de snapshot ou des tests UI automatisés pour :

- premier lancement ;
- aucune conversation ;
- chargement de modèle ;
- erreur de chargement ;
- génération longue ;
- annulation ;
- modèle absent ;
- erreur MCP ;
- API active ;
- restauration de sauvegarde ;
- import/document extrait ;
- téléchargement annulé/repris ;
- mémoire dynamique ;
- erreur iCloud.

### P2 — Réduire les états locaux du chat

`ChatView` possède environ une douzaine d’`@State` locaux. Plusieurs concerns devraient être extraits : export, téléchargement d’attachement, édition, instructions, workspace, slash help et bannière de feedback. Le `@State` privé suit les règles SwiftUI, mais l’initialisation et la coordination peuvent devenir difficiles à raisonner.

### P2 — Audit d'accessibilité approfondi

Actions à vérifier sur macOS, iPad et iPhone :

- focus et raccourcis clavier ;
- ordre VoiceOver ;
- libellés non basés sur l’icône ;
- tailles dynamiques ;
- largeur des traductions françaises ;
- contraste des badges de statut ;
- état générateur/cancel avec annonce d’activité ;
- navigation vers les sources de documents ;
- labels des boutons Copier/Importer/Exporter ;
- comportement réduit des animations ;
- surfaces minimales utilisables en fenêtre réduite.

### P2 — Cohérence produit

Uniformiser les messages d’état, les erreurs, les actions de récupération, les libellés d’export et les conventions de navigation. Les écrans techniques doivent conserver les informations secondaires comme la mémoire et le débit dans une zone secondaire.

## 8. Documents, Markdown et contenu non fiable

### Points forts

- L’extraction PDF utilise PDFKit et Vision.
- Les formats sont explicitement limités aux capacités prises en charge.
- Les passages sont bornés et accompagnés de numéros de source.
- Chaque source affichée doit correspondre à un segment envoyé au modèle.
- Les données extraites ne sont pas automatiquement considérées comme instructions.

### P1 — Durcir les limites

Centraliser et tester :

- nombre maximal de fichiers ;
- taille maximale totale ;
- nombre maximal de pages ;
- nombre maximal de caractères ;
- taille d’extrait ;
- profondeur/récursion d’archives ;
- fichiers Unicode/nom très long ;
- PDF chiffré ;
- PDF avec liens ou contenu malformé ;
- fichiers dont l’extraction échoue partiellement ;
- images corruptes ;
- texte/CSV avec caractères de contrôle.

### P1 — Validation end-to-end des citations

Créer une suite qui confirme que chaque référence visible pointe exactement sur le segment inclus dans le prompt. Ajouter des tests pour la pagination, le découpage, les lignes, les zones image et les documents tronqués.

## 9. Tests

### Couverture existante

Le dépôt contient 17 fichiers de tests couvrant notamment :

- découplage des conversations ;
- import/export de documents ;
- génération et paramètres ;
- persistance ;
- stockage documentaire ;
- skills ;
- slash commands ;
- appels d’outils ;
- MCP ;
- modèle et bibliothèque ;
- iCloud ;
- benchmark ;
- parsing Markdown ;
- serveur API ;
- performances et fonctions.

Le nombre exact de tests doit être produit sur une machine avec les composants Xcode nécessaires.

### P0 — Rétablir l’exécution locale

Lors du premier contrôle, le build macOS était bloqué par l’absence du Metal Toolchain (`cannot execute tool 'metal'`). Le composant a depuis été installé et `xcrun -f metal` résout désormais le compilateur. La suite de tests macOS complète et le test ciblé iCloud ont ensuite réussi ; le test de non-suppression avant écriture durable du tombstone fait partie de cette validation.

### P1 — Ajouter les portes de validation

- tests macOS unitaires ;
- build iOS Simulator ;
- build macOS Release ;
- tests iOS Simulator ciblés ;
- tests UI sur macOS si un host Mac est disponible ;
- tests appareils Apple Silicon ;
- analyse Statique Swift ;
- vérification de la documentation ;
- build du site ;
- vérification des liens ;
- export des résultats et couverture CI ;
- artefacts de crash/diff en cas d’échec.

## 10. CI et distribution

### État actuel

`.github/workflows/ci.yml` exécute actuellement :

- test macOS sur `macos-latest` ;
- build iOS Simulator sur `macos-latest` ;
- build macOS Release et conservation d’un résumé/artefact `.xcresult` ;
- contrôles statiques du site, du catalogue de chaînes et des liens Markdown locaux sur Ubuntu.

Le script du site vérifie les fichiers requis et les liens locaux sans servir ni analyser le HTML complet.

### P1 — Améliorations CI

- épingler une version Xcode exacte ou une matrice connue ;
- déclarer clairement macOS/iOS SDK et version du Metal Toolchain ;
- utiliser `-configuration Debug` pour les tests ;
- ajouter une étape Release macOS ;
- ajouter une matrice iPhone/iPad Simulator ;
- conserver les logs `xcresult` ;
- publier un résumé court des tests ;
- afficher les liens cassés avec leur origine ;
- vérifier les traductions et clés `xcstrings` ;
- analyser les dépendances Swift Package ;
- lancer les tests uniquement sur les chemins touchés lorsque pertinent ;
- ajouter les tags de branche et les portes de release.

### P2 — Outillage de release

- activer les symboles/bibliothèques pour les crash reports ;
- automatiser changelog, build number et export ;
- vérifier les entitlements ;
- tester les App Groups ;
- tester iCloud capabilities ;
- tester les widgets après mise à jour ;
- préparer des captures macOS/iPad/iPhone ;
- documenter les prérequis Apple Silicon ;
- ajouter une checklist release reproductible.

## 11. Dépendances

### Points positifs

- Dépendances principales résolues par commits fixes dans `Package.resolved`.
- MLX Swift LM, MLX, Swift Transformers, Tokenizers et EventSource sont identifiés.
- La bibliothèque de modèles dépend principalement de packages Apple/Hugging Face compatibles.

### P2 — Gouvernance des dépendances

- vérifier les mises à jour automatiquement ;
- enregistrer les licences ;
- vérifier les dépendances transitives ;
- construire avec versions minimales et dernières versions ;
- supprimer les dépendances inutilisées ;
- journaliser la compatibilité entre `mlx-swift-lm`, `mlx-swift` et le SDK Swift ;
- ajouter une procédure de downgrade après régression d’architecture MLX.

## 12. Documentation

### Points forts

- `README.md` décrit clairement les fonctionnalités, benchmarks et plateformes.
- `Agent.md` et `AGENTS.md` fournissent un contexte produit solide.
- `SECURITY.md`, `CONTRIBUTING.md` et `CHANGELOG.md` sont présents.
- Les conventions Benchmarks et Skills sont documentées.

### P2 — Synchroniser la documentation

Recommandations :

- ajouter une matrice de modèles réellement vérifiés ;
- distinguer capacités annoncées, expérimentales et validées ;
- publier les versions macOS/iOS/Xcode testées ;
- conserver un journal des benchmark builds Release/Debug ;
- ajouter un guide troubleshooting pour Metal Toolchain ;
- documenter les limites exactes du stockage, du sync et des imports ;
- ajouter un diagramme d’état du lifecycle génération/modèle ;
- documenter les procédures de restauration et de quarantaine ;
- traduire les nouvelles informations techniques en anglais professionnel.

## 13. Priorités de mise en œuvre

### P0 — Avant toute release

1. Suite macOS complète, build macOS Release et build iOS Simulator (terminés avec succès).
2. Ajouter les tests de reprise critiques pour les données locales.
3. Vérifier manuellement les principaux écrans sur macOS/iPhone/iPad.

### P1 — Durabilité et sécurité

1. Introduire une machine d’état unique pour le lifecycle chat/modèle.
2. Ajouter résolution de conflit iCloud ou copie locale des collisions.
3. Ajouter tests de génération pendant changement de conversation/API.
4. Durcir les confirmations, processus et sorties MCP.
5. Ajouter timeout global et quotas à l’API locale.
6. Étendre la matrice CI avec Release, SDK, résultats et couverture.
7. Revoir entièrement l’interface pour obtenir une expérience plus simple et plus proche d’Ollama.

### P2 — Maintenabilité

1. Découper `LocalChatViewModel`, `LocalChatEngine`, `ChatView` et MCP.
2. Réduire les états locaux SwiftUI et les responsabilités des vues.
3. Extraire les stores plus spécialisés.
4. Augmenter les tests UI et les snapshots d’états.
5. Mettre en place la gouvernance des dépendances.

### P3 — Expansion produit

1. Résolution avancée des conflits iCloud.
2. Comparaison et historique des benchmarks.
3. RAG hybride enrichi avec filtres.
4. Modes d’administration plus fins pour MCP.
5. Compatibilité API étendue.
6. Outils d’export/diagnostic locaux.

## 13 bis. Refonte complète de l’interface

Objectif : rendre Local MLX plus propre, plus directe et plus proche de l’expérience Ollama, tout en conservant une identité native Apple et les capacités propres au produit.

La refonte ne doit pas simplement recopier Ollama : elle doit conserver le chat hors ligne, les documents, les modèles locaux, les skills, MCP, l’API locale et les widgets, avec une hiérarchie plus calme et moins de densité technique.

### Direction visuelle

- Interface principalement claire, avec fond neutre, surfaces sobres et bordures fines.
- Sidebar compacte, stable et facile à scanner.
- Accent visuel limité : une couleur principale, un statut lisible, peu de badges.
- Typographie native, sans décoration excessive ni ombrage marqué.
- Espaces généreux, lignes horizontales discrètes et alignements constants.
- Éviter les panneaux empilés, cartes décoratives et animations permanentes.
- Préserver Liquid Glass uniquement lorsque la plateforme et le SDK le permettent déjà ; ne pas en faire une base de l’identité.
- Conserver des surfaces adaptatives sans largeur ni hauteur strictement codée en dur.

### Navigation Ollama-like

- Sidebar principale centrée sur :
  - Nouveau chat ;
  - Chats récents ;
  - Recherche ;
  - Modèle actif ;
  - Bibliothèque ;
  - Documents ;
  - Réglages.
- Afficher un modèle compact, de haut niveau, puis déplacer les réglages techniques dans les écrans dédiés.
- Remplacer les titres de section trop nombreux par une navigation claire et mémorisable.
- Sur iPhone, utiliser les onglets essentiels et déplacer l’historique complet dans une feuille ou une navigation dédiée.
- Sur macOS/iPad, conserver `NavigationSplitView` avec une sidebar fine et un détail large.
- Montrer les conversations épinglées et les projets sans alourdir la liste.
- Ajouter des raccourcis clavier visibles pour Nouveau chat, Recherche, Historique et Modèle.

### Écran principal de chat

- La conversation occupe l’espace central, avec une largeur de lecture confortable.
- Le modèle actif, le statut et les actions principales restent visibles mais secondaires.
- Le composer doit être compact, arrondi avec retenue, fixe près du bas et stable pendant la génération.
- Regrouper Pièce jointe, Skills, Documents, Voix et Envoyer dans une barre d’action lisible.
- Faire des actions d’arrêt, régénération, copie et modification des messages des boutons clairs.
- Afficher les réponses longues dans une lecture continue, sans cartes autour de chaque message.
- Dissocier visuellement l’utilisateur, l’assistant et les métadonnées techniques.
- Replier automatiquement les détails techniques : tokens, vitesse, temps, mémoire, sources.
- Garder les sources de documents directement accessibles sous la réponse concernée.
- Afficher les états Loading, Ready, Generating, Stopping, Unloaded et Error dans une ligne de statut unique.

### Page des modèles

- Présenter les modèles sous forme de liste ou grille dense selon l’espace disponible.
- Hiérarchie : nom du modèle, famille, taille, état, compatibilité, puis actions.
- Proposer une barre de recherche simple, des catégories Texte/Vision, Installed/Available et des tris.
- Monter `Charge`, `Télécharger`, `Mettre à jour` ou `Supprimer` comme actions principales selon l’état.
- Montrer les limitations de mémoire sans jargon inutile, avec un détail explicatif disponible.
- Après téléchargement, retourner immédiatement à une vue claire Ready / Retry / Cancelled.
- Éviter les écrans techniques comme destination principale pour choisir un modèle.

### Bibliothèque et téléchargement

- Lancer un téléchargement depuis une action explicite.
- Afficher une progression continue mais professionnelle : fichier, pourcentage, débit, temps restant.
- Garder une présentation compacte pendant les longues attentes.
- Montrer clairement les états Preparing, Resolving Files, Downloading, Verifying et Installing.
- Permettre Annuler et Réessayer sans masquer l’erreur réelle.
- Déplacer les détails du cache, modèle géré et désinstallation dans une vue secondaire.

### Documents

- Transformer les collections documentaires en une vue de bibliothèque simple :
  - nom ;
  - nombre de documents ;
  - taille ;
  - date ;
  - recherche.
- Garder l’action Ajouter des documents visible.
- Afficher les documents ajoutés sous forme de liste compacte avec état d’extraction.
- Les sources doivent ouvrir un aperçu local propre avec repère de page ou de ligne.
- Ne pas mélanger navigation documentaire et chat.
- Préserver les transitions vers le chat via une action explicite `Ajouter au chat`.

### Réglages

- Le hub doit rester proche des réglages système macOS.
- Conserver les catégories, mais réduire les options visibles sur chaque écran.
- Grouper les sections par objectifs utilisateur :
  - Général ;
  - Chat ;
  - Modèles ;
  - Documents ;
  - Intégrations ;
  - Confidentialité ;
  - Stockage ;
  - À propos.
- Déplacer les options expérimentales, benchmarks et diagnostics en sections avancées repliées.
- Afficher les autorisations, API, iCloud, MCP et mémoire comme états visibles plutôt que comme simples interrupteurs.
- Conserver tous les libellés anglais comme source et les traductions françaises synchronisées.

### États et feedback

- Ajouter des états visuels complets pour chaque opération :
  - vide ;
  - chargement ;
  - succès ;
  - erreur ;
  - annulation ;
  - retry ;
  - hors ligne ;
  - permissions insuffisantes.
- Les erreurs doivent rester proches de l’action concernée.
- Éviter les toasts multiples et les alertes à répétition.
- Utiliser icône + texte + action de récupération ; ne pas porter seule la signification sur la couleur.
- Préserver les préférences de mouvement réduit et taille dynamique.

### Responsive

Construire une refonte responsive, pas une adaptation limitée à deux largeurs fixes :

- macOS compact : sidebar minimale, chat lisible ;
- macOS large : sidebar + liste historique optionnelle + chat ;
- iPad portrait : sidebar adaptative ou navigation compacte ;
- iPad paysage : colonne navigation + détail ;
- iPhone compact : onglets essentiels + feuilles de contenu ;
- iPhone plus grand : mêmes primitives avec davantage d’espace de lecture.

### Cohérence native

- Utiliser les contrôles SwiftUI natifs : `NavigationSplitView`, `TabView`, `Form`, `Sheet`, `Toolbar`, `Menu`, `ProgressView` et boutons sémantiques.
- Préserver les raccourcis, menus de barre, widgets, Live Activities et App Intents.
- Utiliser les SF Symbols pour les actions courantes, pas comme substitut de texte.
- Respecter le safe area, les zones tactiles et les tailles dynamiques.
- Éviter les implémentations de navigation propres à une plateforme pour imiter Ollama si elles dégradent les conventions Apple.

### États UI à prototyper

Avant implémentation globale, produire des prototypes ciblés pour :

- nouveau chat ;
- chat avec modèle chargé ;
- chat sans modèle ;
- historique vide ;
- catalogue de modèles ;
- téléchargement ;
- erreur de chargement ;
- bibliothèque documentaire ;
- workspace documentaire ;
- source de réponse ;
- MCP désactivé/actif/en erreur ;
- API locale active ;
- réglages principaux ;
- premier lancement ;
- iPhone compact ;
- iPad split ;
- macOS compact.

### Approche recommandée

1. Définir un système visuel minimal : fond, surfaces, séparateurs, typographie, couleurs, contrôles.
2. Refonte du shell principal : sidebar, navigation, chat et composer.
3. Refonte des écrans secondaires : modèles, documents, historique et réglages.
4. Harmoniser les états vide, chargement, erreur, succès et annulation.
5. Valider sur macOS, iPhone et iPad.
6. Migrer progressivement les écrans existants pour éviter une régression majeure.


## 14. Plan recommandé en phases

### Phase 1 — Stabilisation

- Suite complète de tests macOS réussie après installation du Metal Toolchain.
- Builds macOS Release et iOS Simulator réussis.
- Tests de reprise ajoutés pour le rollback d’un import interrompu après déplacement partiel et la reprise d’un import validé quand l’index manque.
- Établir et documenter une release build reproductible.

### Phase 2 — Concurrence et intégrité

- La machine d’état du chat remplace les booléens mutables qui pouvaient se contredire pour le chargement, la génération, le benchmark, le déchargement et le reset ; les requêtes API restent comptées séparément car elles peuvent être concurrentes.
- Les tests couvrent désormais les transitions de chargement, génération, reset, déchargement, benchmark, les limites API et les erreurs de chargement ; les tests d’intégration de mémoire sur appareils restent à faire.
- Résoudre les conflits iCloud restants ; l’échec d’écriture du tombstone est désormais propagé et testé avant suppression distante.
- Ajouter des tests de collision de données.

### Phase 3 — Sécurité opérationnelle

- Les lancements MCP stdio sont limités à `npx` et `uvx`; les timeouts invalident le processus et chaque outil exige une confirmation ponctuelle, sans faire confiance à `readOnlyHint`.
- Les confirmations affichent le serveur, la cible de transport avec les secrets censurés, l’outil, sa description et ses arguments.
- L’API locale limite les générations simultanées, le débit des requêtes et la durée de génération.
- Les limites restantes — notamment l’absence de sandbox système pour les packages MCP — sont décrites dans `SECURITY.md`.

### Phase 4 — Maintenabilité

- La politique de lancement MCP stdio est extraite dans `LocalMCPCommandPolicy.swift`; le découpage des autres gros services reste à faire.
- Réduire les dépendances globales.
- Augmenter les tests UI/accessibilité.
- La CI collecte désormais les résultats macOS, construit macOS Release et vérifie le catalogue/localisation ainsi que les liens de documentation ; le pin exact de Xcode et la gouvernance des dépendances restent ouverts.

### Phase 5 — Produit

- Étendre les formats documentaires uniquement après validation locale.
- Améliorer les diagnostics modèle/mémoire.
- Proposer une meilleure expérience de résolution iCloud.
- Ajouter des fonctions exportables uniquement avec opt-in explicite.

## 15. Résultats des contrôles effectués

### Changements réalisés depuis l’audit

- Le shell de chat, la navigation et les listes d’historique/modèles ont été simplifiés pour réduire les panneaux décoratifs et clarifier les actions.
- Les espaces documentaires, l’introduction, la configuration de l’API locale, les réglages de génération, l’inspecteur du chat, la comparaison et les détails de modèle utilisent maintenant des sections et lignes plus sobres, tout en conservant les explications de confidentialité et les actions existantes.
- La sélection du détail d’un modèle passe par un bouton accessible distinct des contrôles de téléchargement.
- Les échecs de chargement/sauvegarde des ressources MCP, d’export/suppression de l’historique des benchmarks et de glisser-déposer de fichiers sont maintenant signalés au lieu d’être ignorés.
- Les erreurs de chargement, d’enregistrement et de suppression des ressources de l’inspecteur de chat ne sont plus ignorées silencieusement.
- L’échec de configuration de la session audio iOS est maintenant annoncé à proximité de la commande de lecture vocale, avec un message localisé.
- La suppression iCloud n’efface plus le fichier distant avant que le tombstone soit enregistré ; les erreurs de synchronisation sont désormais exposées à l’interface.
- La synchronisation iCloud s’interrompt sans écriture si une conversation distante est encore en téléchargement ou illisible, afin d’éviter de remplacer son contenu par une copie locale potentiellement obsolète.
- Les noms de source des extraits documentaires sont normalisés une seule fois, de sorte que les libellés montrés dans les citations correspondent à ceux réellement transmis au modèle, sans altérer les noms de fichiers conservés.
- Les recherches de workspace invalident les réponses asynchrones obsolètes lors d’un changement d’espace ou de requête, et ne bloquent plus une nouvelle recherche avec l’état d’une ancienne.
- Le détail du Skills Center suit maintenant la sélection visible après une recherche ou un filtre, au lieu de conserver l’ancien skill hors du résultat courant.
- L’identité et les actions des skills se replient en disposition verticale/grille quand l’espace horizontal manque, afin d’éviter le débordement des commandes sur iPhone et les fenêtres étroites.
- Le guide Agent.md décrit maintenant correctement l’indexation BM25 et le reclassement/rappel sémantiques NaturalLanguage locaux déjà implémentés.
- Le filtre de famille HF reflète désormais la requête réellement affichée, y compris les recherches initiales et la saisie manuelle.
- Les commandes compactes du mode de raisonnement et de la dictée annoncent maintenant leur action et leur état à VoiceOver, même lorsque l’interface n’affiche que leur icône.
- La pagination Hugging Face ne charge plus automatiquement toutes les pages quand le bouton « Load More Models » apparaît ; chaque page supplémentaire reste déclenchée explicitement.
- Le filtre de taille et le tri du catalogue utilisent maintenant la taille totale exacte quand elle existe, sinon le poids estimé, plutôt que de classer ces modèles comme inconnus.
- La pagination du catalogue borne le nombre de résultats, restaure la limite précédente après un échec pour permettre une vraie nouvelle tentative, et expose l’erreur sans masquer les modèles déjà chargés.
- Les métadonnées des fiches de modèles passent en lignes empilées sur les largeurs compactes et autorisent le retour à la ligne sur les largeurs plus grandes, au lieu de tronquer les valeurs.
- Les opérations exclusives du chat partagent maintenant un `ChatOperationState`; un reset peut attendre la fin d’une génération annulée sans perdre son propre état.
- Les destinations et arguments sensibles MCP sont censurés dans les vues de configuration et de confirmation ; les tests vérifient la censure des arguments stdio et des paramètres sensibles d’URL.
- La validation des exécutables MCP est isolée de l’orchestration transport dans un type de politique dédié et directement testable.
- Le centre de comparaison utilise un état vide SwiftUI natif et distingue l’absence totale de modèles du besoin d’en installer un second.
- L’annulation d’une comparaison garde l’action verrouillée jusqu’à la fin du déchargement MLX, évitant de lancer deux comparaisons pendant le nettoyage.
- La navigation des réglages macOS utilise une liste de sélection native, tandis que l’iPhone/iPad conserve un sélecteur compact adapté à l’écran.
- Le catalogue Hugging Face expose maintenant la tâche, l’architecture, les langues, les modèles de base, les tags, la révision épinglée, les fichiers sélectionnés avec leurs tailles exactes disponibles et les indicateurs de popularité dans la fiche détaillée.
- Les filtres Coding/Reasoning ne classent plus tous les modèles Qwen ou DeepSeek par simple nom de famille; la catégorie mémoire utilise les paramètres connus et les poids, et « Larger Models » décrit la taille plutôt qu’une performance non mesurée.
- Le volet macOS garde un titre d’application stable (« Local MLX »), indépendant du titre de la section affichée dans le détail.
- Les recommandations du catalogue et de l’assistant tiennent compte de la plateforme ; le profil automatique devient le défaut pour adapter la mémoire et le préfill à l’appareil, à la température et au mode d’alimentation.

### Contrôles réussis

- La suite de tests Swift macOS complète a réussi après installation du Metal Toolchain.
- La suite macOS réussit aussi après l’ajout des tests sur les filtres de catalogue précis, le nettoyage des métadonnées Hugging Face et leur conservation pendant l’hydratation des tailles.
- Le build générique iOS Simulator réussit également avec les nouvelles fiches de métadonnées et les filtres partagés du catalogue.
- Les builds macOS Release et iOS Simulator ont réussi.
- Le test iCloud ciblé a réussi, y compris le cas où l’écriture du tombstone échoue et doit préserver le fichier distant.
- La suite macOS valide aussi que les placeholders et les conversations distantes illisibles n’entraînent pas l’envoi d’une version locale à leur place.
- Un test vérifie que le libellé de citation affiché est identique au libellé sérialisé dans le contexte documentaire du prompt.
- Les tests de reprise du stockage couvrent le rollback avant commit et la finalisation après commit avec index manquant.
- La suite couvre aussi la sérialisation des transitions ChatOperationState et le retour à l’état idle après échec de chargement.
- Le catalogue `Localizable.xcstrings` est un JSON valide avec des traductions anglaises et françaises pour les nouvelles chaînes.
- `git diff --check` et la validation JSON du catalogue de chaînes réussissent après cette itération.
- Le YAML CI est valide ; la commande de synthèse `xcresulttool` et le nouveau contrôle localisation/documentation ont été exécutés localement.
- `git diff --check` ne signale pas d’erreur de whitespace.
- Cette itération : suite complète macOS réussie, build iOS Simulator réussi et catalogue de chaînes validé en JSON.
- Le build générique iOS Simulator réussit après l’ajout de la protection contre les conversations iCloud distantes en attente ou illisibles.
- Aucun `fatalError`, `preconditionFailure`, `try!`, `as!`, TODO, FIXME ou HACK n’a été trouvé dans les fichiers Swift audités.
- Le contrôle du site a réussi : tous les fichiers requis sont présents et aucun lien local cassé n’a été détecté.
- Les protections loopback, Keychain, quarantaines, limites de taille et écriture atomique ont été confirmées dans le code.

### Contrôle non terminé

- L’inspection visuelle macOS n’est pas confirmée : Xcode est resté sur une boîte de dialogue d’ouverture et aucune vue n’a été validée à l’écran. Les interactions clavier/VoiceOver et les appareils iPhone/iPad restent à vérifier.
- La refonte d’interface est progressive ; des écrans secondaires et les tests UI restent à couvrir.
- Le gain réel de tokens/s n’est pas affirmé sans benchmarks comparables sur chaque appareil, modèle et état thermique.
- Le connecteur/MCP Xcode n’est pas disponible dans cette session ; les builds et tests restent exécutables via `xcodebuild`.
- Le build iOS Simulator réussit, mais signale encore l’API audio `AVAudioNode.installTap` dépréciée depuis iOS 27 dans la dictée.

## 16. Conclusion

Local MLX possède déjà plusieurs qualités essentielles : modèles locaux, sérialisation des sessions MLX, intégrité des conversations, API loopback, segmentation des données sensibles, contrôles MCP et architecture native multi-plateforme.

Les prochaines améliorations à plus forte valeur sont :

1. rendre iCloud entièrement résistant aux conflits ;
2. ajouter une couverture de reprise pour le stockage ;
3. simplifier les composants centraux de génération ;
4. ajouter des tests UI, puis valider visuellement les écrans sur chaque plateforme ;
5. améliorer la matrice CI et les validations sur appareils ;
6. durcir les outils externes et les quotas API.
