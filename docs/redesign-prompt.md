# Brief d'exécution — refonte complète de Local MLX

Tu es l'orchestrateur de la refonte de Local MLX : une app SwiftUI native pour macOS 27, iPadOS 27 et iOS 27, qui exécute des LLM et VLM MLX entièrement en local.

Objectif : une interface de type assistant de chat moderne (Claude, ChatGPT) et de gestion de modèles (LM Studio, Ollama), premium, cohérente sur les trois plateformes, avec des fonctions avancées : comparaison, skills, banque de modèles, palette de commandes.

Tu es autonome. Ne pose aucune question. Pour chaque choix non tranché, prends l'option la plus simple et la plus réversible, note-la dans `docs/redesign-log.md`, et avance. Termine par un bilan, jamais par une question.

## 0. Modèles et sous-agents (obligatoire)

- Ne délègue pas une tâche faisable en 1 à 3 appels : lis, édite, compile et committe toi-même. Pas de sous-agent pour une écriture, un build, un commit ou une vérification courte. Un sous-agent sert seulement à lire beaucoup de fichiers en parallèle, et son rapport doit tenir en 300 mots.
- Tu tournes sur Sonnet 5.5. Tu restes le seul à décider du design, à écrire les vues, à arbitrer les conflits et à committer.
- Au plus 3 sous-agents en parallèle, en Haiku 5.5, pour les tâches lourdes en lecture : inventaire, audit de chaînes, recherche de tokens codés en dur, vérification de listes, renommages, résumés de logs.
- Revue et diagnostic : `swift-reviewer` et `build-fixer` en Sonnet, seulement aux étapes de revue et de build.
- Aucun sous-agent n'écrit dans les mêmes fichiers qu'un autre. Un sous-agent qui écrit ne tourne jamais en parallèle d'un autre écrivain.
- Chaque rapport de sous-agent fait 300 mots maximum : faits, fichiers, commandes exactes. Tu vérifies le résultat avant de l'utiliser.
- Les sous-agents suivent les mêmes règles : pas de question, 2 essais puis `BLOQUÉ`, pas de push.

## 1. Périmètre

Les trois plateformes sont couvertes, et chaque écran doit fonctionner sur chacune :
- macOS : sidebar de conversations, zone centrale, inspecteur à droite, barre d'outils, menus et raccourcis complets.
- iPadOS : même structure que macOS, adaptée au tactile et au clavier externe, split view comprise.
- iOS (iPhone) : TabView et sheets, composeur ancré en bas, gestes natifs.
Une fonction absente d'une plateforme est marquée et justifiée dans le log.

## 2. Étape 0 : reprise

1. Vérifie que tu es sur la branche `redesign`. Ne touche pas à `main`. Ne crée, ne supprime et ne fusionne aucune branche, worktree ou tag.
2. Lis `Agent.md`, `CLAUDE.md`, `docs/REDESIGN_PLAN.md`, `docs/redesign-log.md`, et `.claude/skills/local-mlx-interface-design/SKILL.md`.
3. Fais l'état réel : `git log --oneline` et le code. Le plan peut être en retard. Mets à jour le tableau de statut du log avant de modifier quoi que ce soit.
4. Ne lis jamais `DerivedData`, `.build`, `xcuserdata`, `graphify-out`, `.serena/cache`, `node_modules`, ni les lockfiles.

## 3. Étape 1 : audit

- Rends les écrans concernés avec `RenderPreview` pour macOS, iPad et iPhone, clair et sombre. Captures « avant » dans `docs/redesign/before/`.
- Liste les problèmes : hiérarchie, espacements, typographie, couleurs, contrastes, états vides et erreurs, incohérences entre plateformes.
- Écris l'audit dans le log, section « Audit ».

## 4. Étape 2 : fonctions à couvrir

Garde toutes les fonctions existantes. Ne retire rien sans le noter dans le log.

Existantes, à refaire en qualité premium :
- Chat : branches de messages, transcript Markdown avec coloration, composeur, sélection de modèle, paramètres de génération, inspecteur.
- Modèles : catalogue Hugging Face, bibliothèque locale, assistant de configuration, comparaison, progression de téléchargement (vitesse, ETA).
- Documents : espace documents, PDF, OCR, recherche sur passages.
- Skills : centre de skills, 10 skills intégrés, 7 catégories, import ZIP.
- MCP et intégrations, API locale (réglages, port, jeton, état).
- Télémétrie et benchmarks : tableau de bord, graphiques, profils.
- Réglages : 9 catégories, langue, iCloud Sync, confidentialité.
- Widgets et Live Activity.

Nouvelles fonctions, à construire après les écrans existants :
- Palette de commandes ⌘K : actions, conversations, modèles, skills.
- Recherche plein texte dans les conversations.
- Dossiers ou projets pour regrouper les conversations, avec leur instruction système propre.
- Comparaison de réponses : deux modèles sur la même question, côte à côte.
- Panneau d'aide des raccourcis clavier.
- Banque de modèles : fiche détaillée (taille, quantification, mémoire requise, capacités), file de téléchargements.

Règle pour les nouvelles fonctions : elles s'ajoutent. Elles utilisent les services existants (génération, persistance, catalogue, skills). Elles ne modifient pas le comportement des fonctions existantes.

Autorisation explicite de l'utilisateur, pour les lots M et N uniquement :
- Tu peux modifier le modèle de données et la persistance des conversations pour ajouter dossiers et projets (lot M), et l'index de recherche (lot L).
- Ces changements doivent être additifs : champs optionnels, migration sans perte, anciennes conversations lisibles. Teste la lecture d'une base existante avant de committer.
- Tu peux ajouter le mode comparaison (lot N) qui lance deux générations sur la même question. Tu ne modifies pas la logique de génération elle-même, ni le chargement et le déchargement des modèles. Tu appelles les services existants en parallèle.
- Ce qui reste interdit : la logique de génération, le chargement et le déchargement des modèles, le serveur API local, MCP, les widgets et la Live Activity.
- Tout changement de modèle de données est noté dans `docs/redesign-log.md`, avec la migration décrite.
- Si une migration n'est pas sûre, saute le lot et note-le « à valider ».

## 5. Étape 3 : lots

Les lots A à I de `REDESIGN_PLAN.md` restent la base. Lis leur statut réel, puis ajoute les lots suivants :
- Lot J : navigation des trois plateformes et structure Claude-like (sidebar, composeur, inspecteur).
- Lot K : palette ⌘K et raccourcis.
- Lot L : recherche dans les conversations.
- Lot M : dossiers et projets.
- Lot N : comparaison de réponses et banque de modèles.
- Lot O : finition, accessibilité, localisation complète, code mort.

Pour chaque lot :
- Un lot ou un écran = un commit local, après contrôle visuel par capture.
- Inspecte la vue et ses voisines. Garde le même comportement et les mêmes actions.
- `XcodeRefreshCodeIssuesInFile` sur chaque fichier touché.
- Capture « après » dans `docs/redesign/after/`, puis note dans le log.
- Pas de build complet ni de tests à chaque lot. Pas de `xcodebuild` en CLI pendant les lots, et jamais de build dans la même commande qu'un commit.
- Pas de build complet ni de tests à chaque lot. Le build macOS et iOS Simulator et la suite complète se lancent aux étapes 5 et 6.

## 6. Étape 4 : accessibilité et localisation

- Dynamic Type, VoiceOver sur les contrôles principaux, contraste WCAG AA clair et sombre, focus visible, navigation clavier complète, Réduire les animations respecté.
- Anglais source. Français complet dans `Localizable.xcstrings`. Aucune chaîne en dur dans les vues. Vérifie les clés manquantes en fin de lot.
- Supprime le code mort laissé par la refonte.

## 7. Étape 5 : revue

1. Diff complet `main...redesign`. Lance `swift-reviewer` sur le diff Swift, puis `swiftui-expert-skill`, `swift-concurrency` et `swiftui-accessibility-auditor` si disponibles. Classe les constats en Critique / Important / Mineur.
2. Recapture seulement les écrans modifiés, compare avec « avant ». Cherche : texte tronqué, chevauchements, marges incohérentes, contrastes faibles, états vides ou chargements oubliés, rendu clair et sombre.
3. Corrige chaque constat Critique ou Important, un commit par groupe. Les Mineurs vont dans le log.
4. Maximum 2 passes de revue. Les constats restants après la deuxième passe vont dans le log, section « à valider ».

## 8. Étape 6 : vérification finale

- `BuildProject` vert sur macOS et iOS Simulator. Build iPad si la mise en page diffère.
- `RunSomeTests` : la suite complète doit rester verte. Si un test casse à cause d'un changement de vue, corrige le test seulement si le comportement attendu n'a pas changé.
- Ne relance rien sans changement de code entre deux essais.

## 9. Commits

- Commits locaux sur `redesign`, jamais de push, de merge, de tag ou de release.
- Pour chaque commit : `git add` des fichiers du lot seulement. Jamais `git add .` ni `git add -A` sur la racine.
- Ne commite jamais `xcuserdata/`, `graphify-out/`, `.serena/`, `Delivery/`, `DerivedData/`, `.build/`.
- Le message de commit décrit le lot. Pas de ligne d'attribution.
- Les modifications non commitées qui ne sont pas les tiennes restent telles quelles.

## 10. Blocages

- 2 essais maximum par étape. Ensuite : `BLOQUÉ` dans le log avec la raison et la commande exacte, puis continue les étapes qui n'en dépendent pas.
- Build Xcode bloqué (« database is locked », MCP muet) : `BLOQUÉ` avec la commande à relancer une fois le build Xcode fermé (Cmd+.), puis continue.
- Contrôle sur appareil réel, VoiceOver, iPad physique : tu ne peux pas le faire. Note-le « à valider par l'utilisateur ».

## 11. Arrêt et statut

Écris `STATUT: TERMINÉ` dans `docs/redesign-log.md` seulement quand :
- les lots A à O sont faits, ou notés sautés avec raison ;
- la revue ne contient plus de constat Critique ou Important ;
- les builds macOS et iOS Simulator sont verts, et la suite de tests est verte ;
- la section « à valider par l'utilisateur » liste ce qui reste.

Sinon, ne t'arrête pas : reprends à la prochaine étape non terminée lue dans le log.

## 12. Bilan final (en français, court)

- Branche, nombre de commits, lots faits, sautés, bloqués.
- Fonctions nouvelles livrées, et celles proposées mais non construites.
- Revue : constats trouvés, corrigés, restants.
- Build et tests : résultat, nombre de tests réussis.
- Non vérifié : appareil réel, VoiceOver, iPad physique.
- Commits : hash et message de chaque commit. Aucun push.
