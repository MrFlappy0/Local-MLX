# Refonte totale de Local MLX (app, site, logique)

Démarré le 29/12. Base : `main` local (e26eb0d, 11 commits d'avance sur `origin/main`).
Worktree : `~/Developer/worktrees/Local-MLX-2027`. Une branche par lot, fusion dans `main` en local.

## Règles

- Dépôt GitHub **public** : accord obligatoire avant tout push, publication du site, soumission App Store, paiement, suppression définitive, secrets.
- Ne pas écraser ni commiter les fichiers non commités existants (`xcschememanagement.plist`, `docs/app-store/Local-MLX-AppStore.zip`). Ignorer la copie de Téléchargements.
- Deux arrêts seulement : après la phase 1 et après la phase 3. Ensuite tout s'enchaîne.
- Choix techniques sans enjeu : le plus simple, noté ci-dessous.
- Échec : skill `debug`, ne jamais désactiver un test. Même erreur deux fois : changer d'approche. Blocage : noter l'erreur et la commande ici, continuer.
- Contexte ou quota presque épuisé : finir le lot, commiter, cocher, skill `handoff`.
- Rien n'est « terminé » sans preuve.

## Phase 1 — État des lieux (aucune modification de l'app)

- [ ] Lire PROJECT.md, CLAUDE.md, règles Swift, graphify-out, website/
- [ ] Compiler, tester, lancer l'app
- [ ] Captures de chaque écran et page du site, clair et sombre
- [ ] Inventaire : écrans, fonctions, modèles, skills, MCP, dépendances
- [ ] Mesures : lancement, chargement, premier token, tok/s, mémoire
- [ ] Cause des échecs CI
- [ ] Liste classée des problèmes, avec preuves
- [ ] **Arrêt 1 : avis**

## Phase 2 — Recherche et idées

- [ ] Comparaison datée : Claude, ChatGPT, Ollama, LM Studio, autres apps locales
- [ ] Nouvelles fonctionnalités classées valeur/coût (projets, recherche, documents, comparaison, prompts, voix, raccourcis, widgets/partage, catalogue avec conseil mémoire)

## Phase 3 — Direction et rendus

- [ ] 3 directions : conversation, barre latérale, catalogue, réglages, premier lancement, widgets, accueil du site ; clair et sombre, grand et petit format
- [ ] Système de design : couleurs, typo, espacements, composants, animations, signature, icône
- [ ] Envoyer les images avec recommandation
- [ ] **Arrêt 2 : choix de la direction et des fonctionnalités**

## Phase 4 — Interface, par lots

- [ ] Chaque lot : zéro avertissement, captures avant/après
- [ ] États : vide, chargement, erreur, génération, hors ligne
- [ ] Conversation : streaming, Markdown/code copiable, arrêt, relance, édition
- [ ] Accessibilité : VoiceOver, clavier, contrastes, taille du texte

## Phase 5 — Logique et technologies

- [ ] Skills et MCP de l'app : déclenchement, fiabilité, permissions, erreurs
- [ ] Architecture : une responsabilité par fichier, concurrence, mémoire, modèles
- [ ] Améliorations MLX vérifiées dans la doc, gain mesuré, pas de dépendance inutile
- [ ] CI réparée

## Phase 6 — Nouvelles fonctionnalités

- [ ] Celles choisies, une par lot, tests de la logique métier

## Phase 7 — Nouveau site

- [ ] Accueil, fonctionnalités, modèles, confidentialité, support, téléchargement
- [ ] Vraies captures, animations sobres, 375/768/1440, accessible, rapide, SEO de base
- [ ] Signaler les pages légales non relues

## Phase 8 — Essai réel et livraison

- [ ] Parcours réel : installation d'un modèle jusqu'à une longue conversation avec outils
- [ ] Performances comparées à la phase 1
- [ ] Captures App Store, relecture, rapport (fait, vérifié, non vérifié, reste)

## Choix et blocages

(à remplir)

## Reprise (29/12, limite d'usage atteinte pendant la phase 1)
- Fait : build macOS sans avertissement du projet ; tests signés 468 réussis, 0 échec, 5 sans résultat ; tests sans signature en local réussis (la panne CI n'est pas reproduite) ; captures du site (clair/sombre, 1440/375) ; écrans principaux de l'app ; Qwen3-8B 4 bits : 44,2 tok/s, 293 tokens en 9,35 s, empreinte mémoire ~4,8 Go.
- CI : dernier succès 18/12 ; échecs 20-21/12 (traductions corrigées depuis ; tests macOS exit 65, hôte de test probablement non lancé sur le runner, non prouvé).
- Reste phase 1 : temps de lancement, chargement, premier token ; écrans Compare, premier lancement, widgets ; rapport classé ; arrêt 1.
- Défauts déjà vus : `.gitignore` n'ignore pas `.env*` ; tableau privacy illisible (colonne étroite) ; sous-titre décalé sur license/contact ; docs cite Xcode 27.3.
- MCP Xcode indisponible en fin de session : build via `xcodebuild`.
