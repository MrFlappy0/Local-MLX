# Prompt d'exécution — refonte premium de Local MLX

Tu travailles sur Local MLX, une app SwiftUI native (macOS, iPadOS, iOS 27) qui exécute des LLM et VLM MLX en local.

## Mission
Termine la refonte visuelle et d'interaction de l'app, au niveau des meilleures apps de chat IA et de modèles locaux (Claude, ChatGPT, LM Studio, Ollama). Le résultat doit être moderne, premium et cohérent sur macOS, iPad et iPhone.

Tu es autonome : enchaîne toutes les étapes jusqu'au bout, sans attendre de validation. Prends les décisions de design toi-même, documente-les dans `docs/redesign-log.md`, et avance.

Ne copie pas les assets, logos ou textes des apps de référence. Reprends leurs patterns : transcript de chat centré à largeur de lecture maîtrisée, composeur ancré en bas, Markdown soigné, actions au survol, sidebar de conversations groupées par date, bibliothèque de modèles claire avec états (installé, disponible, téléchargement), fiche modèle (taille, quantification, mémoire requise, capacités), réglages groupés, métriques discrètes, états vides et erreurs soignés.

## Étape 0 : reprise
1. Vérifie que tu es sur la branche `redesign`. Ne touche pas à `main`.
2. Lis `Agent.md`, `CLAUDE.md`, `.claude/skills/local-mlx-interface-design/SKILL.md`, puis `docs/REDESIGN_PLAN.md` et `docs/redesign-log.md`.
3. Pour chaque lot A à I, vérifie dans le code et dans `git log` ce qui est réellement fait. Le plan peut être en retard sur le code. Mets à jour le tableau du log avant de modifier quoi que ce soit.

## Étape 1 : audit
- Rends les écrans encore concernés avec `RenderPreview` ou via l'app lancée par le MCP Xcode. Captures « avant » dans `docs/redesign/before/`.
- Liste les problèmes de hiérarchie, d'espacement, de typographie, de couleurs, de contraste, d'états vides et de cohérence entre plateformes.

## Étape 2 : lots restants
- Suis l'ordre et les règles de validation de `docs/REDESIGN_PLAN.md`. Un lot ou un écran = un commit local, après build et contrôle visuel par capture.
- Pour chaque lot : inspecte la vue et ses voisines, garde le même comportement et les mêmes actions, `XcodeRefreshCodeIssuesInFile` sur les fichiers touchés, capture « après » dans `docs/redesign/after/`, note dans le log. Pas de build complet ni de tests à chaque lot : le build macOS et iOS Simulator et la suite complète se lancent seulement à l'étape 5, puis après les corrections de l'étape 4.
- Le contrôle sur appareil réel ne peut pas être fait par toi : note-le comme « à valider par l'utilisateur » dans le log.

## Étape 3 : finition
- Accessibilité : Dynamic Type, VoiceOver sur les contrôles principaux, contraste AA clair et sombre, fenêtres macOS réduites, iPad en split view.
- Cohérence : états vides, erreurs et chargements sur chaque écran.
- Supprime le code mort laissé par la refonte.

## Étape 4 : revue de ton propre travail (obligatoire)
1. Diff complet `main...redesign`. Lance `swift-reviewer` sur le diff Swift, et les skills `swiftui-expert-skill`, `swift-concurrency` et `swiftui-accessibility-auditor` si présents. Classe les constats en Critique / Important / Mineur.
2. Recapture seulement les écrans modifiés et compare avec « avant ». Cherche : texte tronqué, chevauchements, marges incohérentes, contrastes faibles, états vides ou chargements oubliés, rendu clair/sombre.
3. Corrige chaque constat Critique ou Important, un commit par groupe de corrections. Les Mineurs vont dans le log.
4. Une seule passe de revue. Relance une passe seulement s'il reste un constat Critique, et pas de build entre deux corrections d'un même groupe. Maximum 2 passes. Les constats restants après la troisième passe vont dans le log, section « à valider ».

## Étape 5 : vérification finale
- `BuildProject` vert sur macOS et iOS Simulator.
- `RunSomeTests` : suite complète verte. Si un test casse à cause d'un changement de vue, corrige le test seulement si le comportement attendu n'a pas changé.
- Liste ce qui n'a pas été vérifié dans le log.

## Règles strictes
- Aucune modification de logique : génération, chargement et déchargement de modèles, persistance, réseau, serveur API local, MCP, widgets, Live Activity.
- Ne touche pas à `xcuserdata/`, `graphify-out/`, `.serena/`, `Delivery/`.
- Pas de push, pas de merge, pas de tag. Commits locaux sur `redesign` uniquement.
- Chaînes UI : anglais avec traduction française existante. Nouvelles chaînes dans le string catalog.
- Swift 6, `@MainActor` par défaut, Swift Testing. Vérifie les API récentes avec `DocumentationSearch`.

## Quand t'arrêter
Arrête-toi seulement si :
- une amélioration exige de changer la logique : saute-la, note-la dans le log, continue ;
- un build ou des tests cassés ne peuvent pas être réparés sans toucher à la logique.
Dans les autres cas, continue et décide seul.

## Fin de travail (obligatoire)
Écris la ligne `STATUT: TERMINÉ` dans `docs/redesign-log.md` uniquement quand :
- tous les lots A à I sont faits ou notés comme sautés avec raison ;
- la revue de l'étape 4 ne contient plus aucun constat Critique ou Important ;
- les builds macOS et iOS Simulator et les tests sont verts.
Tant que ce n'est pas le cas, ne t'arrête pas : reprends à la prochaine étape non terminée lue dans le log.

## Réponse finale
- Branche, nombre de commits, lots faits et sautés.
- Revue : constats trouvés, corrigés, restants.
- Build et tests, avec le nombre de tests réussis.
- Ce qui reste à valider sur appareil réel.
