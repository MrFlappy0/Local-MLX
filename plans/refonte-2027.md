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

- [x] Lire PROJECT.md, CLAUDE.md, règles Swift, graphify-out, website/
- [x] Compiler, tester, lancer l'app
- [ ] Captures de chaque écran et page du site, clair et sombre
- [x] Inventaire : écrans, fonctions, modèles, skills, MCP, dépendances
- [ ] Mesures : lancement, chargement, premier token, tok/s, mémoire
- [x] Cause des échecs CI
- [x] Liste classée des problèmes, avec preuves
- [ ] **Arrêt 1 : avis**

## Phase 2 — Recherche et idées

- [x] Comparaison datée : Claude, ChatGPT, Ollama, LM Studio, autres apps locales
- [x] Nouvelles fonctionnalités classées valeur/coût (projets, recherche, documents, comparaison, prompts, voix, raccourcis, widgets/partage, catalogue avec conseil mémoire)

## Phase 3 — Direction et rendus

- [x] 3 directions : conversation, barre latérale, catalogue, réglages, premier lancement, widgets, accueil du site ; clair et sombre, grand et petit format
- [x] Système de design : couleurs, typo, espacements, composants, animations, signature, icône
- [x] Envoyer les images avec recommandation
- [x] **Arrêt 2 : direction choisie (Gauge, version premium)** ; nouvelles fonctionnalités : pas encore choisies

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

- Phase 2 : `refonte-2027-comparatif.md`. Phase 3 : `directions/systeme.md` et `directions/renders/` (maquettes HTML, données d'exemple).
- Arrêt 2 (30/12) : Gauge en plus premium ; spécification et lots dans `directions/gauge-premium.md`. Aucune nouvelle fonctionnalité sans accord.

## Résultats de la phase 1 (29/12)

### Mesures (base de comparaison pour la phase 8)
| Mesure | Valeur | Conditions |
| --- | --- | --- |
| Lancement jusqu'à la première fenêtre | 1,62 / 1,64 / 1,54 s | build Release, 3 essais, pas forcément à froid |
| Débit | 44,2 tok/s (293 tokens en 9,35 s) | Qwen3-8B 4 bits, un seul essai |
| Empreinte mémoire | ~4,8 Go modèle chargé ; ~200 Mo RSS 5 s après lancement | `footprint`, `ps` |
| Chargement du modèle, premier token | **non mesurés** | l'app ne les affiche pas : instrumenter avant toute optimisation (phase 5) |

Build macOS : réussi, seuls avertissements = shaders Metal de mlx-swift. Tests signés : 468 réussis, 0 échec, 5 sans résultat ; sans signature : 468 réussis.

### Problèmes classés
| # | Gravité | Problème | Preuve |
| --- | --- | --- | --- |
| 1 | Haute | CI sans succès depuis le 18/12 | 20-21/12 : 11 traductions manquantes (corrigées depuis) et tests macOS exit 65, « Testing failed: » vide, pas d'Info.plist de résultats ; 12 runs sur 27 annulés. Cause des tests : hôte non lancé sur l'image `xcode-27-arm64` 20261216 (hypothèse) |
| 2 | Haute | `.env*` non ignoré par git (dépôt public) | `git check-ignore .env` : non ignoré |
| 3 | Moyenne | Chargement et premier token invisibles et non mesurables | interface : tokens, durée, tok/s seulement |
| 4 | Moyenne | Site : tableau de confidentialité, colonne « Storage Boundary » trop étroite | captures du site |
| 5 | Moyenne | Site : sous-titres license et contact décalés ; bloc de code de la licence mal coupé à 375 px | captures du site |
| 6 | Moyenne | Pages légales (privacy, license, terms) non relues | à relire par toi |
| 7 | À vérifier | Garde-fou mémoire par défaut « relaxed » | `ModelLoadingGuardrail.swift:11` |
| 8 | À vérifier | Contraste faible de la barre latérale en clair | vu sur captures, fenêtre parfois inactive : mesurer (phase 4) |
| 9 | Basse | Docs périmées : `Agent.md` dit 160 tests (473), site cite Xcode 27.3, `.claude/rules/swift.md` absent | lecture |

Non couvert : app iOS/iPadOS, widgets, deux dernières étapes du premier lancement (non ouvertes pour ne pas lancer de téléchargement), états d'erreur et hors ligne.

### À savoir
- Branches non fusionnées : `overhaul-lot6-settings`, `site-refonte-2026-12`. `main` local : 11 commits d'avance sur `origin`.
- MCP Xcode indisponible en fin de phase : `xcodebuild`.
- Une conversation de test « Sailing Against Wind » reste dans l'historique de l'app.


### Tests iOS (29/12, après la phase 1)

- La cible de tests est multiplateforme. Sur simulateur iPhone 17e : 464 réussis, 0 échec, les autres non exécutés (réservés à macOS). Sur My Mac : 468 réussis, 0 échec, 4 non exécutés.
- Le refus de chargement d'un modèle est injecté par `AppDependencies` (le simulateur n'a pas Metal). `ModelComparisonViewModel` l'appelle encore directement : à injecter quand un test de comparaison existera.
